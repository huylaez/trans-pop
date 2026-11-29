import AppKit
import Carbon.HIToolbox
import OSLog

/// What a grab attempt found, and how.
struct GrabResult {
    enum Method: String {
        case accessibility
        case menuCopy = "menu Copy"
        case menuCopyDisabled = "menu Copy disabled"
        case keyCopy = "simulated ⌘C"
        case skipped
    }

    /// The selected text, or nil when nothing is selected.
    var text: String?
    var method: Method
    var appName: String
}

protocol TextGrabber {
    func grab() async throws -> GrabResult
}

enum TextGrabError: LocalizedError {
    case accessibilityNotGranted
    case secureInputActive

    var errorDescription: String? {
        switch self {
        case .accessibilityNotGranted:
            "Cần quyền Accessibility."
        case .secureInputActive:
            "Không đọc được text khi đang nhập mật khẩu."
        }
    }
}

/// Tries, in order: Accessibility → the app's Copy menu item → a synthesized ⌘C.
final class SelectedTextGrabber: TextGrabber {
    private let axReader = AXSelectionReader()
    private let menuCopy = MenuCopyAction()
    private let keyCopy = KeyCopyAction()
    private let pasteboardGuard = PasteboardGuard()
    private let logger = Logger(subsystem: "local.transpop.TransPop", category: "textgrab")

    private static let safariBundleID = "com.apple.Safari"

    func grab() async throws -> GrabResult {
        guard AccessibilityPermission.isTrusted else { throw TextGrabError.accessibilityNotGranted }
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            return GrabResult(text: nil, method: .skipped, appName: "TransPop")
        }
        let appName = app.localizedName ?? app.bundleIdentifier ?? "unknown app"

        let appElement = AXUIElement.application(pid: app.processIdentifier)
        appElement.setMessagingTimeout(0.5)

        if let text = axReader.selectedText(in: appElement) {
            logger.notice("Got selection via Accessibility")
            return GrabResult(text: text, method: .accessibility, appName: appName)
        }

        let timeout: Duration = app.bundleIdentifier == Self.safariBundleID ? .milliseconds(400) : .milliseconds(200)

        switch menuCopy.lookup(in: appElement) {
        case .found(let item):
            let text = await pasteboardGuard.copiedText(timeout: timeout) {
                try menuCopy.press(item)
            }
            logger.notice("Menu Copy returned \(text == nil ? "nothing" : "text", privacy: .public)")
            return GrabResult(text: text, method: .menuCopy, appName: appName)
        case .disabled:
            logger.notice("Copy menu item is disabled: no selection")
            return GrabResult(text: nil, method: .menuCopyDisabled, appName: appName)
        case .notFound:
            guard !IsSecureEventInputEnabled() else { throw TextGrabError.secureInputActive }
            await keyCopy.waitForModifierRelease()
            let text = await pasteboardGuard.copiedText(timeout: timeout) {
                keyCopy.postCommandC()
            }
            logger.notice("Simulated ⌘C returned \(text == nil ? "nothing" : "text", privacy: .public)")
            return GrabResult(text: text, method: .keyCopy, appName: appName)
        }
    }
}
