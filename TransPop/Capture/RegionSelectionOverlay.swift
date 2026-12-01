import AppKit

/// Lets the user drag a rectangle on screen. One borderless overlay window per screen, above other
/// windows (including full-screen apps), slightly dimmed, with a crosshair cursor.
/// Esc, a right-click or a click without dragging cancels.
///
/// macOS only lets the active app change the pointer, so TransPop activates itself while selecting.
/// On cancel it gives activation back right away. After a drag it stays active, so the popup that
/// follows is an ordinary key window (Esc, ⌘C); the popup gives activation back when it closes.
/// Handing activation back before showing the popup left the keyboard with the other app.
/// The windows exist only while selecting.
final class RegionSelectionOverlay {
    /// Smaller drags count as a click and cancel.
    static let minimumSize: CGFloat = 4

    private var windows: [OverlayWindow] = []
    /// Gets the area (nil when cancelled) and the app that was active before selecting.
    private var completion: ((CGRect?, NSRunningApplication?) -> Void)?
    private var previousApp: NSRunningApplication?

    var isActive: Bool { !windows.isEmpty }

    /// Shows the overlay. `completion` gets the area in AppKit screen coordinates, or nil when cancelled,
    /// plus the app to give activation back to after a drag.
    /// - Parameter previousApp: Used when TransPop itself is frontmost, e.g. a popup was just closed and
    ///   its app hasn't taken activation back yet.
    func begin(previousApp fallback: NSRunningApplication? = nil, completion: @escaping (CGRect?, NSRunningApplication?) -> Void) {
        cancel()
        self.completion = completion
        let pointer = NSEvent.mouseLocation
        windows = NSScreen.screens.map { screen in
            let window = OverlayWindow(screen: screen)
            window.selectionView.onFinish = { [weak self] rect in self?.finish(rect) }
            window.onCancel = { [weak self] in self?.cancel() }
            return window
        }
        for window in windows {
            window.orderFrontRegardless()
        }
        let frontmost = NSWorkspace.shared.frontmostApplication
        previousApp = frontmost?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? fallback : frontmost
        NSApp.activate()
        // The window under the pointer takes key focus so Esc works there.
        (windows.first { NSMouseInRect(pointer, $0.frame, false) } ?? windows.first)?.makeKey()
        NSCursor.crosshair.push()
    }

    func cancel() {
        finish(nil)
    }

    private func finish(_ rect: CGRect?) {
        guard isActive else { return }
        NSCursor.pop()
        for window in windows {
            window.orderOut(nil)
        }
        windows = []
        let completion = self.completion
        let app = previousApp
        self.completion = nil
        previousApp = nil
        if rect == nil {
            FocusHandOff.giveBack(to: app)
        }
        completion?(rect, app)
    }
}

/// Gives activation back to the app the user was in before TransPop activated itself.
enum FocusHandOff {
    /// Does nothing when TransPop isn't active any more (the user already switched apps).
    static func giveBack(to app: NSRunningApplication?) {
        guard let app, !app.isTerminated, NSApp.isActive else { return }
        NSApp.yieldActivation(to: app)
        app.activate()
    }

    /// Waits until `app` is active again (usually tens of milliseconds), at most `timeout`.
    static func waitUntilActive(_ app: NSRunningApplication, timeout: Duration = .milliseconds(500)) async {
        let deadline = ContinuousClock.now + timeout
        while !app.isActive, !app.isTerminated, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(5))
        }
    }
}

private final class OverlayWindow: NSPanel {
    let selectionView = SelectionView()
    var onCancel: (() -> Void)?

    init(screen: NSScreen) {
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        acceptsMouseMovedEvents = true
        selectionView.onCancel = { [weak self] in self?.onCancel?() }
        contentView = selectionView
        setFrame(screen.frame, display: false)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}

private final class SelectionView: NSView {
    var onFinish: ((CGRect) -> Void)?
    var onCancel: (() -> Void)?

    private var start: CGPoint?
    private var selection: CGRect?

    private static let dim = NSColor.black.withAlphaComponent(0.22)
    private static let labelAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
        .foregroundColor: NSColor.white,
    ]

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseMoved(with event: NSEvent) {
        NSCursor.crosshair.set()
    }

    override func mouseDown(with event: NSEvent) {
        start = convert(event.locationInWindow, from: nil)
        selection = nil
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        let point = convert(event.locationInWindow, from: nil)
        selection = CGRect(
            x: min(start.x, point.x),
            y: min(start.y, point.y),
            width: abs(point.x - start.x),
            height: abs(point.y - start.y)
        ).intersection(bounds)
        NSCursor.crosshair.set()
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            start = nil
            selection = nil
        }
        guard let selection, let window,
              selection.width >= RegionSelectionOverlay.minimumSize,
              selection.height >= RegionSelectionOverlay.minimumSize else {
            onCancel?()
            return
        }
        onFinish?(window.convertToScreen(convert(selection, to: nil)))
    }

    override func rightMouseDown(with event: NSEvent) {
        onCancel?()
    }

    override func draw(_ dirtyRect: NSRect) {
        Self.dim.setFill()
        bounds.fill()
        guard let selection, selection.width > 0, selection.height > 0 else { return }

        // The selected area is shown undimmed.
        NSColor.clear.setFill()
        selection.fill(using: .copy)

        NSColor.white.withAlphaComponent(0.9).setStroke()
        let border = NSBezierPath(rect: selection.insetBy(dx: 0.5, dy: 0.5))
        border.lineWidth = 1
        border.stroke()

        drawSizeLabel(for: selection)
    }

    /// "320 × 120" in points, under the area's bottom-right corner (above it when there's no room).
    private func drawSizeLabel(for selection: CGRect) {
        let text = NSAttributedString(
            string: "\(Int(selection.width.rounded())) × \(Int(selection.height.rounded()))",
            attributes: Self.labelAttributes
        )
        let textSize = text.size()
        let padding = CGSize(width: 6, height: 3)
        let size = CGSize(width: ceil(textSize.width) + padding.width * 2, height: ceil(textSize.height) + padding.height * 2)
        var origin = CGPoint(x: selection.maxX - size.width, y: selection.minY - size.height - 6)
        if origin.y < bounds.minY { origin.y = selection.maxY + 6 }
        origin.x = min(max(origin.x, bounds.minX), bounds.maxX - size.width)
        origin.y = min(max(origin.y, bounds.minY), bounds.maxY - size.height)

        let box = CGRect(origin: origin, size: size)
        NSColor.black.withAlphaComponent(0.7).setFill()
        NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()
        text.draw(at: CGPoint(x: box.minX + padding.width, y: box.minY + padding.height))
    }
}
