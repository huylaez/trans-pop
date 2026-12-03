import Foundation

/// What a rewrite feature asks of a model: its prompt, how it splits long text (by sentences, by
/// paragraphs), and which output rules its answers must pass. How long a piece may be is the
/// model's business (`ModelCapacity`). Each feature (fix grammar, polish, …) has its own task;
/// `ModelRewriter` runs any of them the same way.
protocol RewriteTask {
    /// The system prompt. Includes `TaggedPrompt.textIsNotARequest`.
    var instructions: String { get }
    /// The line before the tagged text, given the tag's name.
    func task(tag: String) -> String
    /// Pieces of at most `maxLength` characters (the model's limit); joining them gives back the text.
    func pieces(of text: String, maxLength: Int) -> [String]
    /// Checked in order on every answer; the first failure rejects it.
    var rules: [OutputRule] { get }
}
