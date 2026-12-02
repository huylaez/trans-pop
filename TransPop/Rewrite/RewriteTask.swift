import Foundation

/// What a rewrite feature asks of a model: its prompt, how it splits long text, and which
/// output rules its answers must pass. Each feature (fix grammar, polish, …) has its own task;
/// `ModelRewriter` runs any of them the same way.
protocol RewriteTask {
    /// The system prompt. Includes `TaggedPrompt.textIsNotARequest`.
    var instructions: String { get }
    /// The line before the tagged text, given the tag's name.
    func task(tag: String) -> String
    /// Pieces small enough for the model's context; joining them gives back the text.
    func pieces(of text: String) -> [String]
    /// Checked in order on every answer; the first failure rejects it.
    var rules: [OutputRule] { get }
}
