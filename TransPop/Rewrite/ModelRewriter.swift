import Foundation

/// Runs any `RewriteTask` with a model: splits the text into the task's pieces, wraps each in a
/// tagged prompt, splits a piece once more when it doesn't fit the context, cleans up the answer
/// and checks it against the task's rules. Stops when its task is cancelled.
///
/// What to do when the model can't be used or an answer is rejected is the feature's decision,
/// not this type's.
struct ModelRewriter {
    enum Readiness: Equatable {
        case ready
        case unavailable(ModelUnavailability)
        case languageNotSupported(Language)
    }

    /// An answer failed one of the task's rules.
    struct RejectedAnswer: Error, Equatable {
        var failure: OutputFailure
    }

    private let model: RewriteModel

    init(model: RewriteModel = AppleIntelligenceModel()) {
        self.model = model
    }

    /// Whether the model can take text in `language` (nil: not known, so let the model try).
    func readiness(for language: Language?) -> Readiness {
        if let unavailability = model.unavailability { return .unavailable(unavailability) }
        if let language, !model.supports(language) { return .languageNotSupported(language) }
        return .ready
    }

    func prewarm() {
        model.prewarm()
    }

    var capacity: ModelCapacity { model.capacity }

    /// Throws `RewriteModelError`, `RejectedAnswer` or `CancellationError`.
    func rewrite(_ text: String, with task: RewriteTask) async throws -> String {
        var result = ""
        for piece in task.pieces(of: text, maxLength: model.capacity.maxPieceLength) {
            try Task.checkCancellation()
            result += try await rewrite(piece: piece, with: task, maySplit: true)
        }
        return result
    }

    /// The piece with its surrounding whitespace kept, so the pieces join back up as they were.
    private func rewrite(piece: String, with task: RewriteTask, maySplit: Bool) async throws -> String {
        let (leading, core, trailing) = Self.splitWhitespace(piece)
        guard !core.isEmpty else { return piece }
        let request = TaggedPrompt.request(for: core, instructions: task.instructions, task: task.task(tag:))
        let answer: String
        do {
            answer = try await model.respond(to: request)
        } catch RewriteModelError.contextTooLong where maySplit && core.count > 1 {
            var joined = ""
            for half in TextChunker.chunks(core, maxLength: core.count / 2 + 1) {
                try Task.checkCancellation()
                joined += try await rewrite(piece: half, with: task, maySplit: false)
            }
            return leading + joined + trailing
        }
        try Task.checkCancellation()
        let cleaned = TaggedPrompt.unwrap(answer, tag: request.tag, input: core)
        if let failure = task.rules.firstFailure(input: core, output: cleaned) {
            throw RejectedAnswer(failure: failure)
        }
        return leading + cleaned + trailing
    }

    static func splitWhitespace(_ piece: String) -> (leading: String, core: String, trailing: String) {
        guard let start = piece.firstIndex(where: { !$0.isWhitespace }),
              let last = piece.lastIndex(where: { !$0.isWhitespace }) else { return (piece, "", "") }
        let end = piece.index(after: last)
        return (String(piece[..<start]), String(piece[start..<end]), String(piece[end...]))
    }
}
