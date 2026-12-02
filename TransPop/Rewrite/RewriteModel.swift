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
    /// A custom LLM's settings are wrong (shown to the user, no fallback, or a wrong key would go
    /// unnoticed).
    case serviceRefused(ServiceIssue)
    /// A custom LLM couldn't be reached for now (offline, timeout, rate limit, server error);
    /// the feature falls back to Apple Intelligence.
    case serviceUnreachable(String)
    /// The answer was cut off at the response limit.
    case cutOff
    case failed(String)
}

/// Why a custom LLM service refused a request: a settings problem the user has to fix.
nonisolated enum ServiceIssue: Equatable, Sendable {
    case notConfigured
    case invalidURL(CustomLLMConfiguration.URLProblem)
    case keyRefused
    case notFound
    case badRequest(String)
    case unreadableAnswer

    var message: String {
        switch self {
        case .notConfigured: "Add the custom LLM's API URL and model in Settings."
        case .invalidURL(let problem): problem.message
        case .keyRefused: "The API key was refused."
        case .notFound: "Check the API URL and model."
        case .badRequest(let detail): detail.isEmpty ? "The server refused the request." : "The server refused the request: \(detail)"
        case .unreadableAnswer: "The server's answer couldn't be read."
        }
    }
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
