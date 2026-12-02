import ApplicationServices

/// Where a selection was when it was grabbed: the app, its focused element and the selected
/// range (when Accessibility reports them). Used to put a result back in its place, and to tell
/// whether the selection has changed since.
struct SelectionTarget {
    let appElement: AXUIElement
    let focused: AXUIElement?
    let range: CFRange?

    init(appElement: AXUIElement, focused: AXUIElement?) {
        self.appElement = appElement
        self.focused = focused
        self.range = focused.flatMap(Self.selectedRange(of:))
    }

    /// False when the app now has another element focused or another range selected. Unknown
    /// (Accessibility doesn't report them) counts as unchanged.
    func isUnchanged() -> Bool {
        guard let focused else { return true }
        guard let current = try? appElement.element(kAXFocusedUIElementAttribute) else { return true }
        guard CFEqual(current, focused) else { return false }
        guard let range, let currentRange = Self.selectedRange(of: current) else { return true }
        return range.location == currentRange.location && range.length == currentRange.length
    }

    static func selectedRange(of element: AXUIElement) -> CFRange? {
        guard let value = try? element.rawValue(of: kAXSelectedTextRangeAttribute),
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range) else { return nil }
        return range
    }
}
