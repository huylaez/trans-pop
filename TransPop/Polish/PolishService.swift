import Foundation

nonisolated struct PolishResult: Equatable, Sendable {
    /// The text that was polished (trimmed).
    var input: String
    var text: String

    var hasChanges: Bool { text != input }
}

nonisolated enum PolishError: LocalizedError, Equatable, Sendable {
    case noText
    case tooLong
    case unavailable(ModelUnavailability)
    case notSupported(Language)
    case guardrailViolation
    case failed

    var errorDescription: String? {
        switch self {
        case .noText:
            "No text selected."
        case .tooLong:
            "Polish works on up to \(PolishService.characterLimit.formatted()) characters."
        case .unavailable(.appleIntelligenceNotEnabled):
            "Polish needs Apple Intelligence. Turn it on, or use a custom LLM."
        case .unavailable(.modelNotReady):
            "Polish needs Apple Intelligence, which is still getting ready."
        case .unavailable(.deviceNotEligible):
            "Polish needs Apple Intelligence, which this Mac doesn't support."
        case .notSupported(let language):
            "Polish isn't available for \(language.displayName)."
        case .guardrailViolation:
            "Apple Intelligence can't polish this text."
        case .failed:
            "Couldn't polish this text."
        }
    }
}

/// Polishes text with the model. No fallback: spelling fixes aren't a polish, so when the model
/// can't be used or its answer is rejected, the popup says so.
final class PolishService {
    nonisolated static let characterLimit = 5_000

    private let rewriter: ModelRewriter
    private let task: PolishTask
    private let detector: LanguageDetecting
    private let log = AppLog(category: "polish")

    init(rewriter: ModelRewriter = ModelRewriter(),
         task: PolishTask = PolishTask(),
         detector: LanguageDetecting = LanguageDetector()) {
        self.rewriter = rewriter
        self.task = task
        self.detector = detector
    }

    func prewarm() {
        rewriter.prewarm()
    }

    func polish(_ rawText: String) async throws -> PolishResult {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw PolishError.noText }
        guard text.count <= Self.characterLimit else { throw PolishError.tooLong }

        let language = detector.detect(text)
        switch rewriter.readiness(for: language) {
        case .unavailable(let reason): throw PolishError.unavailable(reason)
        case .languageNotSupported(let language): throw PolishError.notSupported(language)
        case .ready: break
        }

        do {
            return PolishResult(input: text, text: try await rewriter.rewrite(text, with: task))
        } catch is CancellationError {
            throw CancellationError()
        } catch RewriteModelError.guardrailViolation {
            throw PolishError.guardrailViolation
        } catch RewriteModelError.unavailable(let reason) {
            throw PolishError.unavailable(reason)
        } catch RewriteModelError.unsupportedLanguage {
            if let guess = language ?? detector.bestGuess(text, among: Language.allCases) {
                throw PolishError.notSupported(guess)
            }
            throw PolishError.failed
        } catch {
            log.info("model answer not used: \(error)")
            throw PolishError.failed
        }
    }
}
