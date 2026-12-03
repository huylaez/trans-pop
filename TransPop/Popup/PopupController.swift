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
    /// Called when an action is chosen in the action menu (by key or click).
    var onChooseAction: ((AppAction) -> Void)?
    /// Called when a language is picked in "Translate to…".
    var onChooseLanguage: ((Language) -> Void)?
    /// Called when Esc leaves "Translate to…" (back to the menu).
    var onLeaveLanguageList: (() -> Void)?
    /// Called by "Open Settings" under a settings problem.
    var onOpenSettings: (() -> Void)?
    /// Called with the text to put in place of the selection (Replace).
    var onReplace: ((String) -> Void)?
    /// Whether results offer Replace: true for selected text from the action menu or the menu
    /// bar's grammar items; false for ⌥D and screen areas. Reset when the popup closes.
    var replaceEnabled = false
    /// Set when TransPop activated itself for this popup (screen area); gets activation back on close.
    private var focusReturnApp: NSRunningApplication?

    var isVisible: Bool { panel.isVisible }

    var isShowingActionMenu: Bool { panel.isVisible && state.menuModel != nil }

    /// True when the popup shows a single-word result that has dictionary data.
    var canToggleDictionary: Bool { panel.isVisible && state.word != nil }

    init() {
        panel.contentView = content
        panel.onCancel = { [weak self] in self?.close() }
        panel.onCopy = { [weak self] in self?.copyText() ?? false }
        panel.onKeyDown = { [weak self] event in self?.handleMenuKey(event) ?? false }
        panel.onReplaceKey = { [weak self] in self?.replaceFromKey() ?? false }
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
        replaceEnabled = false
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
        } else if case .actionMenu(let model) = state {
            size = content.applyMenu(ActionMenuView(
                model: model,
                onHover: { [weak self] index in self?.updateMenu { $0.highlight(index) } },
                onChoose: { [weak self] action in self?.onChooseAction?(action) }
            ))
        } else if case .languageList(let chooser) = state {
            size = content.applyLanguageList(LanguageListView(
                chooser: chooser,
                onChoose: { [weak self] language in self?.onChooseLanguage?(language) }
            ))
        } else if case .result(let translation) = state {
            let canReplace = replaceEnabled
            size = content.applyTranslation(translation.text, maxHeight: visibleFrame.height * Self.maxHeightFraction) { [weak self] width in
                TranslationFooterView(
                    width: width,
                    canReplace: canReplace,
                    hasDictionary: translation.word != nil,
                    onCopy: { self?.copyResult() },
                    onReplace: { self?.onReplace?(translation.text) },
                    onDictionary: { self?.toggleDictionary() }
                )
            }
        } else if case .rewrite(let presentation) = state {
            let canReplace = replaceEnabled
            size = content.applyRewrite(presentation, maxHeight: visibleFrame.height * Self.maxHeightFraction) { [weak self] width in
                RewriteFooterView(
                    presentation: presentation,
                    width: width,
                    canReplace: canReplace,
                    onCopy: { self?.copyResult() },
                    onReplace: { self?.onReplace?(presentation.output) },
                    onToggleChanges: { self?.toggleChanges() },
                    onNoteLink: { self?.open($0) }
                )
            }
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
        if case .settingsProblem = state {
            return PopupLink(title: "Open Settings", symbol: "chevron.right", accessibilityLabel: "Open TransPop Settings") { [weak self] in
                self?.close()
                self?.onOpenSettings?()
            }
        }
        return nil
    }

    // MARK: - Action menu

    /// The action menu's keys: a letter runs its item, ↑ ↓ move, Return runs the highlighted one.
    func handleMenuKey(_ event: NSEvent) -> Bool {
        if case .languageList(let chooser) = state {
            return handleLanguageListKey(event, chooser: chooser)
        }
        // Tab: Show changes / Hide changes on a polish result.
        if Int(event.keyCode) == Self.tabKeyCode, !isDictionaryExpanded,
           case .rewrite(let presentation) = state, presentation.canToggleChanges, presentation.hasChanges {
            toggleChanges()
            return true
        }
        guard case .actionMenu(let model) = state else { return false }
        let command = model.command(keyCode: event.keyCode, characters: event.charactersIgnoringModifiers,
                                    shift: event.modifierFlags.contains(.shift))
        switch command {
        case .run(let action):
            onChooseAction?(action)
        case .runHighlighted:
            if let action = model.highlightedAction { onChooseAction?(action) }
        case .moveUp:
            updateMenu { $0.moveHighlight(by: -1) }
        case .moveDown:
            updateMenu { $0.moveHighlight(by: 1) }
        case .ignore:
            // Esc still closes; anything else is swallowed so it never reaches another view.
            return Int(event.keyCode) != 53
        }
        return true
    }

    /// ↑ ↓ move, Return picks, Esc goes back to the menu; every other key goes to the search field.
    private func handleLanguageListKey(_ event: NSEvent, chooser: LanguageChooser) -> Bool {
        switch Int(event.keyCode) {
        case 126: chooser.moveHighlight(by: -1)
        case 125: chooser.moveHighlight(by: 1)
        case 36, 76: if let language = chooser.highlightedLanguage { onChooseLanguage?(language) }
        case 53: onLeaveLanguageList?()
        default: return false
        }
        return true
    }

    private func updateMenu(_ change: (inout ActionMenuModel) -> Void) {
        guard case .actionMenu(var model) = state else { return }
        change(&model)
        guard model != (state.menuModel) else { return }
        state = .actionMenu(model)
        layout()
    }

    /// Switches a rewrite result between the marked and the clean text.
    static let tabKeyCode = 48

    /// ⌘R: Replace, when the result offers it (same as clicking Replace).
    func replaceFromKey() -> Bool {
        guard panel.isVisible, replaceEnabled, !isDictionaryExpanded else { return false }
        switch state {
        case .rewrite(let presentation) where presentation.hasChanges:
            onReplace?(presentation.output)
        case .result(let translation):
            onReplace?(translation.text)
        default:
            return false
        }
        return true
    }

    func toggleChanges() {
        guard panel.isVisible, case .rewrite(var presentation) = state, presentation.canToggleChanges else { return }
        presentation.showsChanges.toggle()
        state = .rewrite(presentation)
        layout()
    }

    /// The Copy button: copies the result (the clean rewritten text, or the translation) and
    /// closes the popup.
    private func copyResult() {
        let text: String
        switch state {
        case .rewrite(let presentation): text = presentation.output
        case .result(let translation): text = translation.text
        default: return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        close()
    }

    private func open(_ link: RewritePresentation.NoteLink) {
        close()
        switch link {
        case .appleIntelligenceSettings:
            if let url = URL(string: "x-apple.systempreferences:com.apple.Siri-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    /// Copies the selection inside the popup, or the whole translation when nothing is selected.
    /// For a rewrite result, the clean text is copied, never the marks: a selection only counts
    /// while the clean text is shown.
    private func copyText() -> Bool {
        let text: String
        if case .rewrite(let presentation) = state {
            let selection = content.textView.selectedRange()
            text = !presentation.showsChanges && presentation.hasChanges && selection.length > 0
                ? (content.textView.string as NSString).substring(with: selection)
                : presentation.output
        } else if isDictionaryExpanded {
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
