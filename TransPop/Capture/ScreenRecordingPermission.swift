import AppKit
import CoreGraphics

/// The Screen Recording permission, needed only to read text in a screen area (⌥⇧D).
/// Nothing asks for it until the user uses that hotkey.
enum ScreenRecordingPermission {
    /// The pane's name in System Settings → Privacy & Security.
    static let paneName = "Screen & System Audio Recording"

    private static let usedKey = "areaTranslate.used"

    static var isGranted: Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// True once "Translate screen area" has been used; until then the menu doesn't offer this permission.
    static func hasUsedAreaTranslation(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: usedKey)
    }

    static func markAreaTranslationUsed(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: usedKey)
    }

    /// Shows the system prompt (first time only) and adds TransPop to the pane's list.
    /// Returns true when access is already granted.
    @discardableResult
    static func request() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    /// Asks when access is missing (which lists TransPop in the pane), then opens the pane.
    static func requestAndOpenSystemSettings() {
        if !request() {
            openSystemSettings()
        }
    }

    static func openSystemSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") else { return }
        NSWorkspace.shared.open(url)
    }
}
