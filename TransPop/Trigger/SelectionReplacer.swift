import AppKit

/// Puts a result back in place of the selection it came from (the popup's Replace). Only offered
/// when the selection was inside the focused, editable element (`SelectionTarget.canReplace`), and
/// checked again here: the same element must still be focused with the same text selected, so the
/// write (or the paste) goes over that selection and nowhere else.
/// 1. Accessibility: set the focused element's selected text, when it can be set and the change
///    shows up in its value;
/// 2. the app's own Edit → Paste menu item, with the user's clipboard put back afterwards;
/// 3. otherwise the result is copied, and the caller says so.
final class SelectionReplacer {
    enum Outcome: Equatable {
        case replaced(Method)
        /// Couldn't replace; the text is on the clipboard instead.
        case copied
        /// The user selected something else (or moved focus) meanwhile; the text is on the clipboard.
        case selectionChanged
    }

    enum Method: String {
        case accessibility
        case pasteMenu = "Paste menu item"
    }

    /// How long to wait for the app to report its selection again after the popup closes.
    /// Measured 2026-12-02: a Chromium-based app (the Claude app) reported no focused element right
    /// after the popup (the key window) closed and its selection again within 100 ms; Edge and
    /// AppKit apps report it at once.
    static let focusReturnTimeout: Duration = .milliseconds(500)

    /// Runs `check` until it returns nil (match) or `timeout` passes; returns the last mismatch.
    static func waitForMatch(timeout: Duration, interval: Duration = .milliseconds(20),
                             check: () -> String?) async -> String? {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        var mismatch = check()
        while mismatch != nil, clock.now < deadline {
            try? await Task.sleep(for: interval)
            mismatch = check()
        }
        return mismatch
    }

    private let pasteboardGuard = PasteboardGuard()
    private let pasteMenu = EditMenuAction.paste
    private let log = AppLog(category: "replace")

    func replace(_ target: SelectionTarget, with text: String) async -> Outcome {
        target.appElement.setMessagingTimeout(0.5)
        let clock = ContinuousClock()
        let started = clock.now
        if let mismatch = await Self.waitForMatch(timeout: Self.focusReturnTimeout, check: { target.mismatch() }) {
            log.info("Selection changed since the grab: \(mismatch)")
            copy(text)
            return .selectionChanged
        }
        log.info("Selection unchanged since the grab (checked after \((clock.now - started).formatted(.units(allowed: [.milliseconds]))))")
        if let focused = target.focused, writeThroughAccessibility(text, into: focused) {
            return .replaced(.accessibility)
        }
        if case .found(let item) = pasteMenu.lookup(in: target.appElement),
           await pasteboardGuard.paste(text, action: { try pasteMenu.press(item) }) {
            return .replaced(.pasteMenu)
        }
        copy(text)
        return .copied
    }

    /// Some apps accept the write but ignore it (web views, custom text engines), so the element's
    /// value must change for this to count; when the value can't be read, the write is trusted.
    private func writeThroughAccessibility(_ text: String, into element: AXUIElement) -> Bool {
        var settable = DarwinBoolean(false)
        guard AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &settable) == .success,
              settable.boolValue else { return false }
        let before = try? element.string(kAXValueAttribute)
        guard element.set(kAXSelectedTextAttribute, to: text as CFString) == .success else { return false }
        guard let before else { return true }
        let after = try? element.string(kAXValueAttribute)
        let changed = after != before
        log.info("Accessibility write \(changed ? "changed" : "did not change") the value")
        return changed
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
