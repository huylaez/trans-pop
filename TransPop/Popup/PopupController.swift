import AppKit

/// Shows, updates and dismisses the translation popup next to the selection or pointer.
final class PopupController {
    /// The collapsed popup grows up to this fraction of the screen height, then scrolls.
    static let maxHeightFraction: CGFloat = 0.4
    /// Same for the expanded dictionary view.
    static let dictionaryMaxHeightFraction: CGFloat = 0.6

    private let panel = PopupPanel()
    private let content = PopupContentView()
    private let speech = SpeechPlayer()
    private var anchor: PopupAnchor = .pointer(.zero)
    private var state: PopupState = .loading
    private var isDictionaryExpanded = false
    private var outsideClickMonitor: Any?
    /// Called whenever the popup closes, for any reason (Esc, a click elsewhere, a hotkey, a link),
    /// so the work behind it (capture, text recognition, translation request) can be cancelled.
    var onClose: (() -> Void)?
    /// Set when TransPop activated itself for this popup (screen area); gets activation back on close.
    private var focusReturnApp: NSRunningApplication?

    var isVisible: Bool { panel.isVisible }

    /// True when the popup shows a single-word result that has dictionary data.
    var canToggleDictionary: Bool { panel.isVisible && state.word != nil }

    init() {
        panel.contentView = content
        panel.onCancel = { [weak self] in self?.close() }
        panel.onCopy = { [weak self] in self?.copyText() ?? false }
    }

    /// Opens the popup next to `anchor` (or moves it there if it is already open).
    /// - Parameter focusReturnApp: The app to give activation back to when the popup closes, when
    ///   TransPop is active for this popup (screen area translation).
    func show(_ state: PopupState, anchor: PopupAnchor, focusReturnApp: NSRunningApplication? = nil) {
        self.anchor = anchor
        apply(state)
        guard !panel.isVisible else { return }
        self.focusReturnApp = focusReturnApp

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
        apply(state)
    }

    /// Expands or collapses the dictionary view of a single-word result.
    func toggleDictionary() {
        guard canToggleDictionary else { return }
        isDictionaryExpanded.toggle()
        if !isDictionaryExpanded { speech.stop() }
        layout()
    }

    /// Closes the popup and gives activation back to the app the user was in, if TransPop took it.
    /// Returns that app, so a caller about to read its selection can wait until it is active again.
    @discardableResult
    func close() -> NSRunningApplication? {
        guard panel.isVisible else { return nil }
        let app = focusReturnApp
        hide()
        FocusHandOff.giveBack(to: app)
        return app
    }

    private func hide() {
        focusReturnApp = nil
        speech.stop()
        panel.orderOut(nil)
        removeOutsideClickMonitor()
        onClose?()
    }

    #if DEBUG
    /// Writes the popup's content to a PNG (layout check without screen recording permission).
    func writeSnapshot(to url: URL) {
        guard let view = panel.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        // The blurred material can't be captured; paint the light tint it shows over a white page.
        content.useSolidBackgroundForSnapshot(true)
        view.cacheDisplay(in: view.bounds, to: rep)
        content.useSolidBackgroundForSnapshot(false)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
    #endif

    // MARK: - Private

    private func apply(_ state: PopupState) {
        self.state = state
        isDictionaryExpanded = false
        speech.stop()
        layout()
    }

    private func layout() {
        let reference = anchor.referencePoint
        let screen = NSScreen.screens.first { NSMouseInRect(reference, $0.frame, false) } ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)

        let size: CGSize
        if isDictionaryExpanded, case .result(let translation) = state, let word = translation.word {
            let view = DictionaryView(
                translation: translation.text,
                word: word,
                onCollapse: { [weak self] in self?.toggleDictionary() },
                onSpeak: { [weak self] in self?.speech.toggle(word.source, language: translation.detectedSource) }
            )
            size = content.applyDictionary(view, maxHeight: visibleFrame.height * Self.dictionaryMaxHeightFraction)
        } else {
            size = content.apply(state, maxHeight: visibleFrame.height * Self.maxHeightFraction, link: link(for: state))
        }

        let frame = PopupPlacement.frame(anchor: anchor, size: size, visibleFrame: visibleFrame)
        panel.setFrame(frame, display: true)
        content.layoutSubtreeIfNeeded()
        panel.invalidateShadow()
    }

    private func link(for state: PopupState) -> PopupLink? {
        if state == .accessibilityNeeded {
            // macOS shows its own dialog for this, with an "Open System Settings" button.
            return PopupLink(title: "Grant access…", symbol: "chevron.right", accessibilityLabel: "Grant \(AccessibilityPermission.accessPhrase())") { [weak self] in
                self?.close()
                AccessibilityPermission.requestAccess()
            }
        }
        if state == .screenRecordingNeeded {
            return PopupLink(title: "Open System Settings", symbol: "arrow.up.forward", accessibilityLabel: "Open \(ScreenRecordingPermission.paneName) settings") { [weak self] in
                self?.close()
                ScreenRecordingPermission.openSystemSettings()
            }
        }
        if state.word != nil {
            return PopupLink(title: "Dictionary", symbol: "chevron.down", accessibilityLabel: "Show dictionary") { [weak self] in
                self?.toggleDictionary()
            }
        }
        return nil
    }

    /// Copies the selection inside the popup, or the whole translation when nothing is selected.
    private func copyText() -> Bool {
        let text: String
        if isDictionaryExpanded {
            text = state.text
        } else {
            let textView = content.textView
            let selection = textView.selectedRange()
            text = selection.length > 0 ? (textView.string as NSString).substring(with: selection) : textView.string
        }
        guard !text.isEmpty else { return false }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        return true
    }

    /// Clicks in other apps close the popup. Global monitors only see events outside this app,
    /// so clicks inside the popup (to select text or press buttons) are unaffected. The clicked app
    /// becomes active by itself, so activation isn't handed back.
    private func installOutsideClickMonitor() {
        removeOutsideClickMonitor()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.panel.isVisible else { return }
                self.hide()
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
