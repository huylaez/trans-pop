#if DEBUG
import Foundation

/// Debug-only: runs texts through a rewrite feature and prints the time and the outcome.
enum RewriteSelfTest {
    /// - Parameter operation: The feature's call; returns a one-line description of the result.
    static func run(_ label: String, texts: [String], operation: (String) async throws -> String) async {
        for text in texts {
            let started = ContinuousClock.now
            let outcome: String
            do {
                outcome = try await operation(text)
            } catch {
                outcome = "failed: \(error.localizedDescription)"
            }
            let elapsed = (ContinuousClock.now - started).formatted(.units(allowed: [.milliseconds]))
            AppLog.print("[selftest \(label)] \(elapsed)\n  in:  \(text)\n  out: \(outcome)")
        }
    }
}
#endif
