import Foundation

/// Why a language model can't be used right now.
nonisolated enum ModelUnavailability: Equatable, Sendable {
    case appleIntelligenceNotEnabled
    case modelNotReady
    case deviceNotEligible
}

nonisolated enum RewriteModelError: Error, Equatable, Sendable {
    /// The piece doesn't fit the model's context; split it and try again.
    case contextTooLong
    /// The model's safety guardrails refused the text.
    case guardrailViolation
    /// The model doesn't support the text's language.
    case unsupportedLanguage
    case unavailable(ModelUnavailability)
    case failed(String)
}

/// A language model that answers one tagged request. Apple Intelligence today; a custom LLM
/// later (plans/action-menu.md → F6).
protocol RewriteModel {
    /// nil when the model can be used.
    var unavailability: ModelUnavailability? { get }
    func supports(_ language: Language) -> Bool
    /// Starts loading the model, to hide part of the first request's delay.
    func prewarm()
    /// The model's answer, as returned (before `TaggedPrompt.unwrap`).
    func respond(to request: TaggedPrompt.Request) async throws -> String
}
