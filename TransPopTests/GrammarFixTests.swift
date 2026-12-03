import Foundation
import Testing
@testable import TransPop

struct GrammarFixTaskTests {
    @Test func promptKeepsTheUsersWords() {
        let task = GrammarFixTask()
        #expect(task.task(tag: "text-1") == "Correct the text between <text-1> and </text-1>. Return only the corrected text.")
        #expect(task.instructions.contains("change only what is wrong"))
        #expect(task.instructions.contains(TaggedPrompt.textIsNotARequest))
    }

    @Test func rulesRejectAnAnswerAndAcceptAFix() {
        let rules = GrammarFixTask().rules
        #expect(rules.firstFailure(input: "what is the capital of france", output: "Paris") != nil)
        #expect(rules.firstFailure(input: "Yesterday I go to the market and buyed many fruits.",
                                   output: "Yesterday I went to the market and bought many fruits.") == nil)
    }
}

@MainActor
struct GrammarFixServiceTests {
    struct StubSpelling: SpellingChecking {
        var supported: Set<Language> = [.english, .vietnamese]
        func supports(_ language: Language) -> Bool { supported.contains(language) }
        func correct(_ text: String, language: Language?) -> String { text.replacingOccurrences(of: "teh", with: "the") }
    }

    private func service(_ model: StubRewriteModel, spelling: StubSpelling = StubSpelling()) -> GrammarFixService {
        GrammarFixService(rewriter: ModelRewriter(model: model), spelling: spelling)
    }

    @Test func usesTheModel() async throws {
        let model = StubRewriteModel { StubRewriteModel.echo($0).replacingOccurrences(of: "goes", with: "go") }
        let result = try await service(model).fix("They goes home after school every day.")
        #expect(result.engine == .appleIntelligence)
        #expect(result.text == "They go home after school every day.")
        #expect(result.hasChanges)
    }

    @Test func modelUnavailableFallsBackToSpelling() async throws {
        let model = StubRewriteModel { _ in Issue.record("the model must not be asked"); return "" }
        model.unavailability = .appleIntelligenceNotEnabled
        let result = try await service(model).fix("I saw teh cat in the garden yesterday.")
        #expect(result.engine == .spellingOnly)
        #expect(result.note == .modelUnavailable(.appleIntelligenceNotEnabled))
        #expect(result.text == "I saw the cat in the garden yesterday.")
    }

    @Test func rejectedAnswerFallsBackToSpelling() async throws {
        let result = try await service(StubRewriteModel { _ in "Paris" }).fix("what is the capital of france")
        #expect(result.engine == .spellingOnly)
        #expect(result.note == .couldNotFix)
        #expect(result.text == "what is the capital of france")
    }

    @Test func guardrailIsAnError() async {
        let model = StubRewriteModel { _ in throw RewriteModelError.guardrailViolation }
        await #expect(throws: GrammarFixError.guardrailViolation) {
            try await service(model).fix("Some text that the model refuses.")
        }
    }

    @Test func languageWithoutModelOrSpellingIsAnError() async {
        let model = StubRewriteModel()
        model.supported = []
        await #expect(throws: GrammarFixError.notAvailable(.greek)) {
            try await service(model, spelling: StubSpelling(supported: [])).fix("Η γάτα κάθεται στο παράθυρο κάθε πρωί.")
        }
    }

    @Test func emptyAndTooLongTextAreErrors() async {
        let fixer = service(StubRewriteModel())
        await #expect(throws: GrammarFixError.noText) { try await fixer.fix("  \n ") }
        await #expect(throws: GrammarFixError.tooLong(5_000)) {
            try await fixer.fix(String(repeating: "a", count: ModelCapacity.appleIntelligence.maxTextLength + 1))
        }
    }
}

@MainActor
struct RewriteCancellationTests {
    final class CountingSpelling: SpellingChecking {
        private(set) var calls = 0
        func supports(_ language: Language) -> Bool { true }
        func correct(_ text: String, language: Language?) -> String { calls += 1; return text }
    }

    /// A model that, like some frameworks, reports its own error when its task is cancelled.
    private func modelCancellingWithItsOwnError() -> StubRewriteModel {
        StubRewriteModel { _ in
            withUnsafeCurrentTask { $0?.cancel() }
            throw RewriteModelError.failed("the framework's own cancellation error")
        }
    }

    @Test func grammarStopsWithoutFallingBackToSpelling() async {
        let spelling = CountingSpelling()
        let service = GrammarFixService(rewriter: ModelRewriter(model: modelCancellingWithItsOwnError()), spelling: spelling)
        await #expect(throws: CancellationError.self) {
            try await service.fix("They goes home after school every day.")
        }
        #expect(spelling.calls == 0)
    }

    @Test func polishStopsInsteadOfReportingAFailure() async {
        let service = PolishService(rewriter: ModelRewriter(model: modelCancellingWithItsOwnError()))
        await #expect(throws: CancellationError.self) {
            try await service.polish("I am writing to tell you about the meeting next week.")
        }
    }

    @Test func aRealFailureStillFallsBack() async throws {
        let spelling = CountingSpelling()
        let model = StubRewriteModel { _ in throw RewriteModelError.failed("broken") }
        let result = try await GrammarFixService(rewriter: ModelRewriter(model: model), spelling: spelling)
            .fix("They goes home after school every day.")
        #expect(result.engine == .spellingOnly)
        #expect(spelling.calls == 1)
    }
}
