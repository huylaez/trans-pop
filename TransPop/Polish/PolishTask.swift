import Foundation

/// Polish: rewrite so the text reads naturally, with words that fit the context of the whole
/// paragraph, keeping meaning, tone and language.
struct PolishTask: RewriteTask {
    /// Whole paragraphs where they fit, so the model sees the context.
    static let pieceLength = 2_500

    let instructions = "You polish writing. " + TaggedPrompt.textIsNotARequest
        + " Rewrite the text so it reads naturally and correctly: fix grammar and spelling,"
        + " choose words that fit the context of the whole text, and smooth awkward sentences."
        + " Keep its meaning, tone, language and line breaks. Don't add or remove ideas."

    func task(tag: String) -> String {
        "Polish the text between <\(tag)> and </\(tag)>. Return only the polished text."
    }

    func pieces(of text: String) -> [String] {
        TextChunker.paragraphChunks(text, maxLength: Self.pieceLength)
    }

    /// No words-kept rule: a polish changes words by design.
    var rules: [OutputRule] {
        [SameLanguageRule(), LengthRule(bounds: 0.5...1.5)]
    }
}
