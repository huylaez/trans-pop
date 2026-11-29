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
    /// Where the selection is on screen, in AppKit screen coordinates, when the app reports it.
    var selectionBounds: CGRect? = nil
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

        let focused = axReader.focusedElement(in: appElement)
        let text = focused.flatMap(axReader.selectedText(of:))
        // Bounds are useful even when the text itself has to come from a copy.
        var bounds = selectionBounds(of: focused)

        if let text {
            logger.notice("Got selection via Accessibility")
            return GrabResult(text: text, method: .accessibility, appName: appName, selectionBounds: bounds)
        }

        let timeout: Duration = app.bundleIdentifier == Self.safariBundleID ? .milliseconds(400) : .milliseconds(200)

        switch menuCopy.lookup(in: appElement) {
        case .found(let item):
            let text = await pasteboardGuard.copiedText(timeout: timeout) {
                try menuCopy.press(item)
            }
            logger.notice("Menu Copy returned \(text == nil ? "nothing" : "text", privacy: .public)")
            if bounds == nil { bounds = selectionBounds(of: axReader.focusedElement(in: appElement)) }
            return GrabResult(text: text, method: .menuCopy, appName: appName, selectionBounds: bounds)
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
            if bounds == nil { bounds = selectionBounds(of: axReader.focusedElement(in: appElement)) }
            return GrabResult(text: text, method: .keyCopy, appName: appName, selectionBounds: bounds)
        }
    }

    private func selectionBounds(of focused: AXUIElement?) -> CGRect? {
        focused.flatMap(axReader.selectionBounds(of:)).flatMap(Self.appKitRect(fromAXRect:))
    }

    /// Converts an Accessibility rect (top-left origin of the primary display) to AppKit screen
    /// coordinates, and drops rects that are not on any screen (some apps report placeholders).
    private static func appKitRect(fromAXRect rect: CGRect) -> CGRect? {
        guard let primary = NSScreen.screens.first else { return nil }
        let converted = PopupPlacement.appKitRect(fromAXRect: rect, primaryScreenHeight: primary.frame.height)
        let onScreen = NSScreen.screens.contains { $0.frame.intersects(converted) }
        return onScreen ? converted : nil
    }
}
