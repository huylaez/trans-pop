import Foundation

/// How a polish shows in the popup: the clean text first (a rewrite marks nearly every word),
/// with "Show changes" to see the marks.
enum PolishPresentation {
    static func make(_ result: PolishResult) -> RewritePresentation {
        RewritePresentation(
            input: result.input,
            output: result.text,
            showsChanges: false,
            canToggleChanges: true,
            noChangesMessage: "Nothing to polish.",
            note: result.customLLMUnreachable ? .init(text: "Your LLM couldn't be reached, so Apple Intelligence was used.") : nil
        )
    }
}
