import ApplicationServices

/// Where a selection was when it was grabbed: the app, its focused element, the selected text the
/// element reported and the selected range. Used to put a result back in its place (Replace).
///
/// Replace is only offered when the selection is known to be **inside the focused element and
/// that element is editable**. Apps keep keyboard focus in a text field while the user selects
/// text elsewhere with the mouse (a chat app's input box while text in a message is selected);
/// writing to the focused element then put the result in the input box instead of the selection.
struct SelectionTarget {
    let appElement: AXUIElement
    let focused: AXUIElement?
    /// The selected text the focused element reported through Accessibility (nil when it didn't).
    let selectedText: String?
    let range: CFRange?
    /// The focused element accepts writes (its selected text or value can be set).
    let isEditable: Bool

    init(appElement: AXUIElement, focused: AXUIElement?, reader: AXSelectionReader = AXSelectionReader()) {
        self.appElement = appElement
        self.focused = focused
        self.selectedText = focused.flatMap(reader.selectedText(of:))
        self.range = focused.flatMap(Self.selectedRange(of:))
        self.isEditable = focused.map(Self.isEditable) ?? false
    }

    /// Whether Replace can be offered for `grabbedText`: the focused element is editable and its
    /// own selection is that text. Text that only a copy could read (the selection is somewhere
    /// Accessibility doesn't report, or outside the focused element) gets Copy only.
    func canReplace(_ grabbedText: String) -> Bool {
        isEditable && Self.sameSelection(selectedText, grabbedText)
    }

    /// Why Replace is or isn't offered, for the log.
    func replaceDiagnosis(_ grabbedText: String) -> String {
        if focused == nil { return "no focused element" }
        if selectedText == nil { return "the focused element doesn't report a selection (read by copying)" }
        if !Self.sameSelection(selectedText, grabbedText) { return "the selection isn't in the focused element" }
        if !isEditable { return "the focused element isn't editable" }
        return "selection in an editable element"
    }

    /// False when the app now has another element focused, another range selected, or another
    /// text selected in that element.
    func isUnchanged(reader: AXSelectionReader = AXSelectionReader()) -> Bool {
        mismatch(reader: reader) == nil
    }

    /// What differs from the grab (for the log), or nil when the selection is still the same.
    func mismatch(reader: AXSelectionReader = AXSelectionReader()) -> String? {
        guard let focused, let selectedText else { return "no selection was recorded at the grab" }
        guard let current = try? appElement.element(kAXFocusedUIElementAttribute) else {
            return "no focused element now"
        }
        guard CFEqual(current, focused) else {
            return "focused element differs (now \(Self.describe(current)), was \(Self.describe(focused)))"
        }
        if let range, let currentRange = Self.selectedRange(of: current),
           range.location != currentRange.location || range.length != currentRange.length {
            return "range differs (now \(currentRange.location)+\(currentRange.length), was \(range.location)+\(range.length))"
        }
        let now = reader.selectedText(of: current)
        guard Self.sameSelection(now, selectedText) else {
            let nowText = now.map { "\"\($0.prefix(40))\" (\($0.count) chars)" } ?? "nothing"
            return "selected text differs (now \(nowText), was \"\(selectedText.prefix(40))\" (\(selectedText.count) chars))"
        }
        return nil
    }

    /// Role, subrole and the start of the value, for the log.
    static func describe(_ element: AXUIElement) -> String {
        let role = (try? element.string(kAXRoleAttribute)) ?? "?"
        let subrole = (try? element.string(kAXSubroleAttribute)).map { "/\($0)" } ?? ""
        return role + subrole
    }

    /// Equal apart from surrounding whitespace (apps differ in whether a trailing newline is part
    /// of the selection).
    static func sameSelection(_ reported: String?, _ grabbed: String?) -> Bool {
        guard let reported, let grabbed else { return false }
        let a = reported.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = grabbed.trimmingCharacters(in: .whitespacesAndNewlines)
        return !a.isEmpty && a == b
    }

    static func selectedRange(of element: AXUIElement) -> CFRange? {
        guard let value = try? element.rawValue(of: kAXSelectedTextRangeAttribute),
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range) else { return nil }
        return range
    }

    /// Text fields and editors let their selected text or value be set; read-only text (a web
    /// page, a message, a label) doesn't. The role alone isn't enough: read-only text views also
    /// report themselves as text areas.
    static func isEditable(_ element: AXUIElement) -> Bool {
        for attribute in [kAXSelectedTextAttribute, kAXValueAttribute] {
            var settable = DarwinBoolean(false)
            if AXUIElementIsAttributeSettable(element, attribute as CFString, &settable) == .success, settable.boolValue {
                return true
            }
        }
        return false
    }
}
