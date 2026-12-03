import Foundation
import FoundationModels

/// The on-device Apple Intelligence model (Foundation Models). One session per request, so no
/// history carries over; greedy sampling, so the same text gives the same answer; guided output,
/// so nothing but the text comes back.
struct AppleIntelligenceModel: RewriteModel {
    @Generable
    struct Answer {
        @Guide(description: "The text from between the tags, rewritten as asked, in the same language")
        var text: String
    }

    private var model: SystemLanguageModel { .default }

    var capacity: ModelCapacity { .appleIntelligence }

    var unavailability: ModelUnavailability? {
        switch model.availability {
        case .available:
            return nil
        case .unavailable(.appleIntelligenceNotEnabled):
            return .appleIntelligenceNotEnabled
        case .unavailable(.deviceNotEligible):
            return .deviceNotEligible
        case .unavailable:
            return .modelNotReady
        }
    }

    func supports(_ language: Language) -> Bool {
        let code = language.localeLanguage.languageCode
        return model.supportedLanguages.contains { $0.languageCode == code }
    }

    func prewarm() {
        guard unavailability == nil else { return }
        LanguageModelSession().prewarm()
    }

    func respond(to request: TaggedPrompt.Request) async throws -> String {
        if let unavailability { throw RewriteModelError.unavailable(unavailability) }
        let session = LanguageModelSession(instructions: request.instructions)
        let options = GenerationOptions(samplingMode: .greedy, maximumResponseTokens: request.maximumResponseTokens)
        do {
            return try await session.respond(to: request.prompt, generating: Answer.self, options: options).content.text
        } catch let error as LanguageModelSession.GenerationError {
            switch error {
            case .exceededContextWindowSize:
                throw RewriteModelError.contextTooLong
            case .guardrailViolation:
                throw RewriteModelError.guardrailViolation
            case .unsupportedLanguageOrLocale:
                throw RewriteModelError.unsupportedLanguage
            default:
                throw RewriteModelError.failed(String(describing: error))
            }
        }
    }
}
