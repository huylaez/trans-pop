import AppKit
import ApplicationServices

/// Accessibility (AX) permission: needed to read selected text and to press menu items in other apps.
enum AccessibilityPermission {
    static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// When access is missing: shows the system prompt (first time only) and opens the Accessibility
    /// pane. Does nothing when access is already granted; use `openSystemSettings()` to just open the pane.
    static func requestAccess() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        if AXIsProcessTrustedWithOptions(options) { return }
        openSystemSettings()
    }

    static func openSystemSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }
}
