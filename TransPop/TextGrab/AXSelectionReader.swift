import ApplicationServices
import OSLog

/// Reads the selected text of the focused element through Accessibility, without touching the clipboard.
struct AXSelectionReader {
    private let logger = Logger(subsystem: "local.transpop.TransPop", category: "textgrab")

    /// Returns the selection, or nil when the app does not expose it through Accessibility.
    func selectedText(in appElement: AXUIElement) -> String? {
        // Electron apps only build their accessibility tree when asked to.
        appElement.set("AXManualAccessibility", to: kCFBooleanTrue)

        let focused: AXUIElement
        do {
            guard let element = try appElement.element(kAXFocusedUIElementAttribute) else {
                logger.debug("No focused element")
                return nil
            }
            focused = element
        } catch {
            logger.debug("Focused element unavailable: \(String(describing: error), privacy: .public)")
            return nil
        }

        if let text = try? focused.string(kAXSelectedTextAttribute), !text.isEmpty {
            return text
        }

        // WebKit views (Safari, Mail, …) expose the selection as a text marker range.
        if let range = try? focused.rawValue(of: "AXSelectedTextMarkerRange"),
           let text = try? focused.rawValue(of: "AXStringForTextMarkerRange", parameter: range) as? String,
           !text.isEmpty {
            return text
        }
        return nil
    }
}
