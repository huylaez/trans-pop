import Foundation

/// Fix grammar: change only what is wrong, keep the user's words.
struct GrammarFixTask: RewriteTask {
    /// Sentences, grouped; well under the 4,096-token context with the answer.
    static let pieceLength = 1_500

    let instructions = "You fix grammar and spelling. " + TaggedPrompt.textIsNotARequest
        + " Keep its language, meaning, tone, wording and line breaks; change only what is wrong."
        + " If nothing is wrong, return it unchanged."

    func task(tag: String) -> String {
        "Correct the text between <\(tag)> and </\(tag)>. Return only the corrected text."
    }

    func pieces(of text: String) -> [String] {
        TextChunker.chunks(text, maxLength: Self.pieceLength)
    }

    var rules: [OutputRule] {
        [SameLanguageRule(), WordsKeptRule(minimum: 0.6), LengthRule(bounds: 0.7...1.3)]
    }
}
