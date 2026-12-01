import AppKit
import ApplicationServices

/// The Accessibility permission, needed to read selected text (⌥D).
enum AccessibilityPermission {
    static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// The permission's name in System Settings → Privacy & Security. macOS 27 renamed the
    /// Accessibility pane to "Device Control and Data Access"; the permission and its APIs are unchanged.
    nonisolated static func paneName(macOSMajorVersion: Int = ProcessInfo.processInfo.operatingSystemVersion.majorVersion) -> String {
        macOSMajorVersion >= 27 ? "Device Control and Data Access" : "Accessibility"
    }

    /// "Accessibility access" or "Device Control and Data Access", for sentences such as "TransPop needs …".
    nonisolated static func accessPhrase(macOSMajorVersion: Int = ProcessInfo.processInfo.operatingSystemVersion.majorVersion) -> String {
        let name = paneName(macOSMajorVersion: macOSMajorVersion)
        return name.hasSuffix("Access") ? name : "\(name) access"
    }

    /// When access is missing: shows the system prompt (first time only) and opens the pane.
    /// Does nothing when access is already granted; use `openSystemSettings()` to just open the pane.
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
