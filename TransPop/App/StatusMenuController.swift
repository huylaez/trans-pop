import AppKit
import OSLog

/// Owns the menu bar icon and its menu.
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let grantAccessItem = NSMenuItem()
    private let grantAccessSeparator = NSMenuItem.separator()
    private let translateItem = NSMenuItem()
    private let onTranslate: () -> Void
    private let onSettings: () -> Void
    private let logger = Logger(subsystem: "local.transpop.TransPop", category: "menu")

    init(onTranslate: @escaping () -> Void, onSettings: @escaping () -> Void) {
        self.onTranslate = onTranslate
        self.onSettings = onSettings
        super.init()
        configureButton()
        buildMenu()
    }

    /// Shows the current hotkey next to "Translate selection".
    func updateShortcut(_ shortcut: Shortcut) {
        if let equivalent = shortcut.menuKeyEquivalent {
            translateItem.keyEquivalent = equivalent
            translateItem.keyEquivalentModifierMask = shortcut.modifiers
        } else {
            translateItem.keyEquivalent = ""
        }
    }

    // MARK: - NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        let trusted = AccessibilityPermission.isTrusted
        grantAccessItem.isHidden = trusted
        grantAccessSeparator.isHidden = trusted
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

        grantAccessItem.title = "Grant Accessibility access…"
        grantAccessItem.target = self
        grantAccessItem.action = #selector(grantAccess)
        menu.addItem(grantAccessItem)
        menu.addItem(grantAccessSeparator)

        translateItem.title = "Translate selection"
        translateItem.target = self
        translateItem.action = #selector(translate)
        menu.addItem(translateItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let quitItem = NSMenuItem(title: "Quit TransPop", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    @objc private func grantAccess() {
        AccessibilityPermission.requestAccess()
    }

    @objc private func translate() {
        onTranslate()
    }

    @objc private func openSettings() {
        onSettings()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
