import CoreGraphics
import CoreText
import Foundation
import Vision

/// Prepares Vision's text recognition once per launch, apart from the read the user asked for.
///
/// The first recognition on a Mac (and after some macOS updates) takes ~12–30 s while Vision compiles
/// its models; cancelling it throws all of that away, so a user who always pressed Esc while waiting
/// would never get past it (measured 2026-12-01: cancelled at 2 s and 8 s, the next run still took
/// 29.5 s). So the preparation runs as its own task on a small sample image: closing the popup cancels
/// the user's read, capture and translation at once, but the preparation keeps going, at most
/// `timeout`, and is then cached by Vision. It only starts when an area is read (after the drag),
/// never at launch. Once it has succeeded, `waitUntilDone()` returns at once for the rest of the launch.
actor ModelWarmUp {
    static let shared = ModelWarmUp(timeout: .seconds(60)) {
        guard let image = sampleImage() else { return false }
        do {
            _ = try await RecognizeDocumentsRequest().perform(on: image)
            return true
        } catch {
            return false
        }
    }

    enum State: Equatable {
        case idle
        case running
        case ready
    }

    private let timeout: Duration
    /// Returns true on success; must stop when its task is cancelled.
    private let work: @Sendable () async -> Bool
    private(set) var state: State = .idle

    init(timeout: Duration, work: @escaping @Sendable () async -> Bool) {
        self.timeout = timeout
        self.work = work
    }

    /// Starts the preparation if it isn't running or done, then waits for it. Returns early when the
    /// calling task is cancelled; the preparation itself keeps running until it finishes or times out.
    func waitUntilDone() async {
        startIfNeeded()
        while state == .running, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    private func startIfNeeded() {
        guard state == .idle else { return }
        state = .running
        let work = self.work
        let timeout = self.timeout
        // Unstructured on purpose: not cancelled with the read that started it.
        Task.detached(priority: .utility) { [weak self] in
            let attempt = Task { await work() }
            let timer = Task {
                try await Task.sleep(for: timeout)
                attempt.cancel()
            }
            let succeeded = await attempt.value
            timer.cancel()
            await self?.finish(succeeded: succeeded)
        }
    }

    /// A failed or timed-out preparation is tried again on the next read.
    private func finish(succeeded: Bool) {
        state = succeeded ? .ready : .idle
    }

    /// A short line of Latin text: enough for Vision to load and compile its detection and
    /// recognition models. Drawn with Core Text so it works off the main thread.
    static func sampleImage() -> CGImage? {
        let width = 480, height = 64
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let font = CTFontCreateWithName("Helvetica" as CFString, 28, nil)
        let text = NSAttributedString(string: "Preparing text recognition", attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 0, green: 0, blue: 0, alpha: 1),
        ])
        context.textPosition = CGPoint(x: 12, y: 22)
        CTLineDraw(CTLineCreateWithAttributedString(text), context)
        return context.makeImage()
    }
}
