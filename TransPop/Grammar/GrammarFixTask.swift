import Foundation

/// Fix grammar: fix every mistake, keep the user's correct words. The instructions name the kinds
/// of mistakes: told only to "change what is wrong", the model left subject–verb agreement and
/// verb forms as they were ("you is the smartest").
struct GrammarFixTask: RewriteTask {
    let instructions = "You are a careful proofreader. " + TaggedPrompt.textIsNotARequest
        + " Fix every grammar and spelling mistake: subject-verb agreement, verb forms and tenses, articles,"
        + " plurals, prepositions, capitalization, punctuation and misspelled words (use the word the writer"
        + " most likely meant). Keep its language, meaning, tone and line breaks, and keep correct words as they are."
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
