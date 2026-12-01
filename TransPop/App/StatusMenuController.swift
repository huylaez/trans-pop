import AppKit

/// Owns the menu bar icon and its menu.
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let grantAccessibilityItem = NSMenuItem()
    private let grantScreenRecordingItem = NSMenuItem()
    private let grantSeparator = NSMenuItem.separator()
    private let translateItem = NSMenuItem()
    private let translateAreaItem = NSMenuItem()
    private let onTranslate: () -> Void
    private let onTranslateArea: () -> Void
    private let onSettings: () -> Void

    init(onTranslate: @escaping () -> Void, onTranslateArea: @escaping () -> Void, onSettings: @escaping () -> Void) {
        self.onTranslate = onTranslate
        self.onTranslateArea = onTranslateArea
        self.onSettings = onSettings
        super.init()
        configureButton()
        buildMenu()
    }

    /// Shows the action's current hotkey next to its menu item.
    func updateShortcut(_ shortcut: Shortcut, for action: HotKeyAction) {
        let item = action == .translateSelection ? translateItem : translateAreaItem
        if let equivalent = shortcut.menuKeyEquivalent {
            item.keyEquivalent = equivalent
            item.keyEquivalentModifierMask = shortcut.modifiers
        } else {
            item.keyEquivalent = ""
        }
    }

    // MARK: - NSMenuDelegate

    /// One item per missing permission, re-checked every time the menu opens. Screen Recording is
    /// only offered once "Translate screen area" has been used, so ⌥D-only users never see it.
    func menuNeedsUpdate(_ menu: NSMenu) {
        grantAccessibilityItem.title = "Grant \(AccessibilityPermission.accessPhrase())…"
        grantAccessibilityItem.isHidden = AccessibilityPermission.isTrusted
        grantScreenRecordingItem.isHidden = !ScreenRecordingPermission.hasUsedAreaTranslation() || ScreenRecordingPermission.isGranted
        grantSeparator.isHidden = grantAccessibilityItem.isHidden && grantScreenRecordingItem.isHidden
    }

    // MARK: - Private

    private func configureButton() {
        guard let button = statusItem.button else { return }
        let image = NSImage(systemSymbolName: "character.bubble", accessibilityDescription: "TransPop")
        image?.isTemplate = true
        button.image = image
        button.toolTip = "TransPop"
    }

    private func buildMenu() {
        menu.delegate = self
        menu.autoenablesItems = false

        grantAccessibilityItem.target = self
        grantAccessibilityItem.action = #selector(grantAccessibility)
        menu.addItem(grantAccessibilityItem)

        grantScreenRecordingItem.title = "Grant Screen Recording access…"
        grantScreenRecordingItem.target = self
        grantScreenRecordingItem.action = #selector(grantScreenRecording)
        menu.addItem(grantScreenRecordingItem)
        menu.addItem(grantSeparator)

        translateItem.title = HotKeyAction.translateSelection.title
        translateItem.target = self
        translateItem.action = #selector(translate)
        menu.addItem(translateItem)

        translateAreaItem.title = HotKeyAction.translateArea.title
        translateAreaItem.target = self
        translateAreaItem.action = #selector(translateArea)
        menu.addItem(translateAreaItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let quitItem = NSMenuItem(title: "Quit TransPop", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    @objc private func grantAccessibility() {
        AccessibilityPermission.requestAccess()
    }

    @objc private func grantScreenRecording() {
        ScreenRecordingPermission.requestAndOpenSystemSettings()
    }

    @objc private func translate() {
        onTranslate()
    }

    @objc private func translateArea() {
        onTranslateArea()
    }

    @objc private func openSettings() {
        onSettings()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
