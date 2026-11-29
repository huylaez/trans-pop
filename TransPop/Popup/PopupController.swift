import AppKit

/// Shows, updates and dismisses the translation popup next to the pointer.
final class PopupController {
    /// The popup grows up to this fraction of the screen height, then scrolls.
    static let maxHeightFraction: CGFloat = 0.4

    private let panel = PopupPanel()
    private let content = PopupContentView()
    private var anchor: PopupAnchor = .pointer(.zero)
    private var outsideClickMonitor: Any?

    var isVisible: Bool { panel.isVisible }

    init() {
        panel.contentView = content
        panel.onCancel = { [weak self] in self?.close() }
        panel.onCopy = { [weak self] in self?.copyText() ?? false }
    }

    /// Opens the popup next to `anchor` (or moves it there if it is already open).
    func show(_ state: PopupState, anchor: PopupAnchor) {
        self.anchor = anchor
        layout(state)
        guard !panel.isVisible else { return }

        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.makeKey()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.1
            panel.animator().alphaValue = 1
        }
        installOutsideClickMonitor()
    }

    /// Changes the content in place, keeping the popup at the same anchor.
    func update(_ state: PopupState) {
        guard panel.isVisible else { return }
        layout(state)
    }

    func close() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        removeOutsideClickMonitor()
    }

    // MARK: - Private

    private func layout(_ state: PopupState) {
        let reference = anchor.referencePoint
        let screen = NSScreen.screens.first { NSMouseInRect(reference, $0.frame, false) } ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let size = content.apply(state, maxHeight: visibleFrame.height * Self.maxHeightFraction)
        let frame = PopupPlacement.frame(anchor: anchor, size: size, visibleFrame: visibleFrame)
        panel.setFrame(frame, display: true)
        content.layoutSubtreeIfNeeded()
        panel.invalidateShadow()
    }

    /// Copies the selection inside the popup, or the whole text when nothing is selected.
    private func copyText() -> Bool {
        let textView = content.textView
        let selection = textView.selectedRange()
        let text = selection.length > 0 ? (textView.string as NSString).substring(with: selection) : textView.string
        guard !text.isEmpty else { return false }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        return true
    }

    /// Clicks in other apps close the popup. Global monitors only see events outside this app,
    /// so clicks inside the popup (to select text) are unaffected.
    private func installOutsideClickMonitor() {
        removeOutsideClickMonitor()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.close()
            }
        }
    }

    private func removeOutsideClickMonitor() {
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
        }
        outsideClickMonitor = nil
    }
}
