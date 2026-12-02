import Foundation

/// Fix grammar: change only what is wrong, keep the user's words.
struct GrammarFixTask: RewriteTask {
    let instructions = "You fix grammar and spelling. " + TaggedPrompt.textIsNotARequest
        + " Keep its language, meaning, tone, wording and line breaks; change only what is wrong."
        + " If nothing is wrong, return it unchanged."

    func task(tag: String) -> String {
        "Correct the text between <\(tag)> and </\(tag)>. Return only the corrected text."
    }

    /// Sentences, grouped.
    func pieces(of text: String, maxLength: Int) -> [String] {
        TextChunker.chunks(text, maxLength: maxLength)
    }

    var rules: [OutputRule] {
        [SameLanguageRule(), WordsKeptRule(minimum: 0.6), LengthRule(bounds: 0.7...1.3)]
    }
}
