import Foundation
import OSLog

/// Logging that exists only in debug builds. In release builds every call is an empty function,
/// and the message (an autoclosure) is never even built, so nothing is printed or logged.
nonisolated struct AppLog: Sendable {
    #if DEBUG
    private let logger: Logger
    #endif

    init(category: String) {
        #if DEBUG
        logger = Logger(subsystem: "local.transpop.TransPop", category: category)
        #endif
    }

    func info(_ message: @autoclosure () -> String) {
        #if DEBUG
        let text = message()
        logger.notice("\(text, privacy: .public)")
        #endif
    }

    func error(_ message: @autoclosure () -> String) {
        #if DEBUG
        let text = message()
        logger.error("\(text, privacy: .public)")
        #endif
    }

    /// Prints to standard output right away (debug builds only).
    static func print(_ message: @autoclosure () -> String) {
        #if DEBUG
        Swift.print(message())
        fflush(stdout)
        #endif
    }
}

/// Collects lines about one translation request and prints them together (debug builds only).
/// In release builds `add` is an empty function and its message is never built.
final class RequestTrace {
    #if DEBUG
    private var lines: [String] = []
    private let prefix: String
    #endif

    init(prefix: String) {
        #if DEBUG
        self.prefix = prefix
        #endif
    }

    func add(_ line: @autoclosure () -> String) {
        #if DEBUG
        lines.append(line())
        #endif
    }

    func discard() {
        #if DEBUG
        lines.removeAll()
        #endif
    }

    func flush() {
        #if DEBUG
        if !lines.isEmpty {
            AppLog.print(lines.map { "[\(prefix)] \($0)" }.joined(separator: "\n"))
        }
        lines.removeAll()
        #endif
    }
}
