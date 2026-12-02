import Foundation

nonisolated struct GrammarFixResult: Equatable, Sendable {
    enum Engine: String, Sendable {
        case appleIntelligence = "Apple Intelligence"
        case spellingOnly = "Spelling only"
    }

    /// Why only spelling was checked.
    enum Note: Equatable, Sendable {
        case modelUnavailable(ModelUnavailability)
        case languageNotSupported(Language)
        /// The model's answer was rejected or the model failed.
        case couldNotFix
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
        }
    }
}

/// Fixes grammar with the model when it can, and falls back to spelling only
/// (`NSSpellChecker`) when the model can't be used, doesn't support the language, fails, or
/// gives an answer the rules reject.
final class GrammarFixService {
    nonisolated static let characterLimit = 5_000

    private let rewriter: ModelRewriter
    private let task: GrammarFixTask
    private let spelling: SpellingChecking
    private let detector: LanguageDetecting
    private let log = AppLog(category: "grammar")

    init(rewriter: ModelRewriter = ModelRewriter(),
         task: GrammarFixTask = GrammarFixTask(),
         spelling: SpellingChecking = SpellingCorrector(),
         detector: LanguageDetecting = LanguageDetector()) {
        self.rewriter = rewriter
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
        switch rewriter.readiness(for: language) {
        case .unavailable(let reason):
            return try spellingOnly(text, language: language, note: .modelUnavailable(reason))
        case .languageNotSupported(let language):
            return try spellingOnly(text, language: language, note: .languageNotSupported(language))
        case .ready:
            break
        }

        do {
            let fixed = try await rewriter.rewrite(text, with: task)
            return GrammarFixResult(input: text, text: fixed, engine: .appleIntelligence)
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
