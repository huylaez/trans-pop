import Foundation

nonisolated struct GrammarFixResult: Equatable, Sendable {
    enum Engine: String, Sendable {
        case appleIntelligence = "Apple Intelligence"
        case customLLM = "Custom LLM"
        case spellingOnly = "Spelling only"
    }

    /// Why only spelling was checked.
    enum Note: Equatable, Sendable {
        case modelUnavailable(ModelUnavailability)
        case languageNotSupported(Language)
        /// The model's answer was rejected or the model failed.
        case couldNotFix
        /// The custom LLM couldn't be reached; Apple Intelligence (or spelling only) was used.
        case customLLMUnreachable
    }

    /// The text that was checked (trimmed).
    var input: String
    var text: String
    var engine: Engine
    var note: Note?

    var hasChanges: Bool { text != input }
}

nonisolated enum GrammarFixError: LocalizedError, Equatable, Sendable {
    case noText
    case tooLong
    case notAvailable(Language?)
    case guardrailViolation
    /// The custom LLM's settings need fixing.
    case service(ServiceIssue)

    var errorDescription: String? {
        switch self {
        case .noText:
            "No text selected."
        case .tooLong:
            "Grammar fixing works on up to \(GrammarFixService.characterLimit.formatted()) characters."
        case .notAvailable(let language?):
            "Grammar check isn't available for \(language.displayName)."
        case .notAvailable(nil):
            "Grammar check isn't available for this language."
        case .guardrailViolation:
            "Apple Intelligence can't check this text."
        case .service(let issue):
            issue.message
        }
    }
}

/// Fixes grammar with the custom LLM when the user chose one, else Apple Intelligence; falls back
/// from an unreachable custom LLM to Apple Intelligence, and to spelling only (`NSSpellChecker`)
/// when the model can't be used, doesn't support the language, fails, or gives an answer the
/// rules reject. A custom LLM's settings problems are shown, not hidden by a fallback.
final class GrammarFixService {
    nonisolated static let characterLimit = 5_000

    private let rewriter: ModelRewriter
    /// The custom LLM, when the user chose it (read for every request).
    private let customRewriter: () -> ModelRewriter?
    private let task: GrammarFixTask
    private let spelling: SpellingChecking
    private let detector: LanguageDetecting
    private let log = AppLog(category: "grammar")

    init(rewriter: ModelRewriter = ModelRewriter(),
         customRewriter: @escaping () -> ModelRewriter? = { nil },
         task: GrammarFixTask = GrammarFixTask(),
         spelling: SpellingChecking = SpellingCorrector(),
         detector: LanguageDetecting = LanguageDetector()) {
        self.rewriter = rewriter
        self.customRewriter = customRewriter
        self.task = task
        self.spelling = spelling
        self.detector = detector
    }

    func prewarm() {
        rewriter.prewarm()
    }

    func fix(_ rawText: String) async throws -> GrammarFixResult {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw GrammarFixError.noText }
        guard text.count <= Self.characterLimit else { throw GrammarFixError.tooLong }

        let language = detector.detect(text)
        var unreachable: GrammarFixResult.Note?
        if let custom = customRewriter() {
            do {
                let fixed = try await custom.rewrite(text, with: task)
                return GrammarFixResult(input: text, text: fixed, engine: .customLLM)
            } catch is CancellationError {
                throw CancellationError()
            } catch RewriteModelError.serviceRefused(let issue) {
                throw GrammarFixError.service(issue)
            } catch RewriteModelError.serviceUnreachable(let reason) {
                log.info("custom LLM unreachable (\(reason)); using Apple Intelligence")
                unreachable = .customLLMUnreachable
            } catch {
                log.info("custom LLM answer not used: \(error)")
                return try spellingOnly(text, language: language, note: .couldNotFix)
            }
        }

        switch rewriter.readiness(for: language) {
        case .unavailable(let reason):
            return try spellingOnly(text, language: language, note: unreachable ?? .modelUnavailable(reason))
        case .languageNotSupported(let language):
            return try spellingOnly(text, language: language, note: unreachable ?? .languageNotSupported(language))
        case .ready:
            break
        }

        do {
            let fixed = try await rewriter.rewrite(text, with: task)
            return GrammarFixResult(input: text, text: fixed, engine: .appleIntelligence, note: unreachable)
        } catch is CancellationError {
            throw CancellationError()
        } catch RewriteModelError.guardrailViolation {
            throw GrammarFixError.guardrailViolation
        } catch RewriteModelError.unavailable(let reason) {
            return try spellingOnly(text, language: language, note: .modelUnavailable(reason))
        } catch RewriteModelError.unsupportedLanguage {
            let guess = language ?? detector.bestGuess(text, among: Language.allCases)
            return try spellingOnly(text, language: language,
                                    note: guess.map(GrammarFixResult.Note.languageNotSupported) ?? .couldNotFix)
        } catch {
            log.info("model answer not used: \(error)")
            return try spellingOnly(text, language: language, note: .couldNotFix)
        }
    }

    private func spellingOnly(_ text: String, language: Language?, note: GrammarFixResult.Note) throws -> GrammarFixResult {
        let spellLanguage = language ?? detector.bestGuess(text, among: Language.allCases)
        if let spellLanguage, !spelling.supports(spellLanguage) {
            throw GrammarFixError.notAvailable(spellLanguage)
        }
        let fixed = spelling.correct(text, language: spellLanguage)
        return GrammarFixResult(input: text, text: fixed, engine: .spellingOnly, note: note)
    }
}
