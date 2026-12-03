import Foundation
import Testing
@testable import TransPop

struct TextChunkerTests {
    @Test func shortTextIsOnePiece() {
        #expect(TextChunker.chunks("Hello world.", maxLength: 100) == ["Hello world."])
    }

    @Test func splitsAtSentenceBoundariesAndLosesNothing() {
        let sentence = "The cache is invalidated whenever the upstream schema changes. "
        let text = String(repeating: sentence, count: 10)
        let pieces = TextChunker.chunks(text, maxLength: 200)
        #expect(pieces.joined() == text)
        #expect(pieces.allSatisfy { $0.count <= 200 })
        #expect(pieces.allSatisfy { $0.hasSuffix(". ") })
    }

    @Test func keepsParagraphBreaksWithThePreviousPiece() {
        let paragraph = String(repeating: "Short sentence here. ", count: 5).trimmingCharacters(in: .whitespaces)
        let text = [paragraph, paragraph, paragraph].joined(separator: "\n\n")
        let pieces = TextChunker.chunks(text, maxLength: 120)
        #expect(pieces.joined() == text)
        #expect(pieces.allSatisfy { $0.count <= 120 })
    }

    @Test func splitsAVeryLongSentenceAtWhitespace() {
        let text = String(repeating: "word ", count: 100)
        let pieces = TextChunker.chunks(text, maxLength: 52)
        #expect(pieces.joined() == text)
        #expect(pieces.allSatisfy { $0.count <= 52 })
    }

    @Test func splitsTextWithoutSpaces() {
        let text = String(repeating: "あ", count: 130)
        let pieces = TextChunker.chunks(text, maxLength: 50)
        #expect(pieces.joined() == text)
        #expect(pieces.allSatisfy { $0.count <= 50 })
    }
}

struct LongTextServiceTests {
    @Test func longTextIsTranslatedPieceByPieceAndJoined() async throws {
        let google = StubGoogle { text, _, _ in
            Translation(text: "T(\(text.trimmingCharacters(in: .whitespacesAndNewlines).count))", detectedSource: "en", word: nil)
        }
        let sentence = String(repeating: "a", count: 99) + ". "
        let text = String(repeating: sentence, count: 60) // ~6,060 characters, over one piece
        let outcome = try await TranslationService(google: google, apple: StubApple(), detector: StubDetector())
            .translate(text, preferences: TranslationPreferences())
        #expect(google.calls.count == 2)
        #expect(google.calls.allSatisfy { $0.text.count <= TextChunker.defaultMaxLength })
        #expect(outcome.translation.text.hasPrefix("T("))
        #expect(outcome.translation.text.contains(" T("))
    }

    @Test func paragraphBreaksSurviveJoining() {
        #expect(TranslationService.joinable("Một.", after: "One.\n\n") == "Một.\n\n")
        #expect(TranslationService.joinable("Hai.", after: "Two. ") == "Hai. ")
    }

    @Test func preprocessorKeepsTextUpToTheNewLimit() {
        let text = String(repeating: "a", count: 12_000)
        #expect(TextPreprocessor.prepare(text)?.count == 12_000)
    }
}

struct TextChunkerParagraphTests {
    @Test func groupsWholeParagraphsAndLosesNothing() {
        let paragraph = String(repeating: "Words in a sentence. ", count: 4)
        let text = [paragraph, paragraph, paragraph].joined(separator: "\n\n")
        let pieces = TextChunker.paragraphChunks(text, maxLength: paragraph.count * 2 + 4)
        #expect(pieces.joined() == text)
        #expect(pieces.count == 2)
    }

    @Test func splitsAParagraphTooLongAtSentences() {
        let paragraph = String(repeating: "A sentence here. ", count: 20)
        let pieces = TextChunker.paragraphChunks(paragraph, maxLength: 60)
        #expect(pieces.joined() == paragraph)
        #expect(pieces.allSatisfy { $0.count <= 60 })
    }
}
