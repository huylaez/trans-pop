import Foundation

/// Everything TransPop can do, as offered in the action menu (⌥E) and the menu bar menu.
nonisolated enum AppAction: CaseIterable, Sendable {
    case translateSelection
    /// Translate into a language picked from a list (action menu only).
    case translateTo
    case fixGrammar
    case polish
    case translateArea
    case fixGrammarArea

    /// The menu bar title. The action menu names "Translate selection" after its target language.
    var title: String {
        switch self {
        case .translateSelection: "Translate selection"
        case .translateTo: "Translate to…"
        case .fixGrammar: "Fix grammar"
        case .polish: "Polish"
        case .translateArea: "Translate screen area"
        case .fixGrammarArea: "Fix grammar in screen area"
        }
    }

    /// Works on the selected text (as opposed to a screen area the user draws).
    var needsSelection: Bool {
        switch self {
        case .translateSelection, .translateTo, .fixGrammar, .polish: true
        case .translateArea, .fixGrammarArea: false
        }
    }

    /// The key that runs it in the action menu: the letter of the matching hotkey (⌥D → D),
    /// with Shift for screen areas, as for ⌥⇧D.
    var menuKey: (character: Character, shift: Bool) {
        switch self {
        case .translateSelection: ("d", false)
        case .translateTo: ("l", false)
        case .fixGrammar: ("g", false)
        case .polish: ("p", false)
        case .translateArea: ("d", true)
        case .fixGrammarArea: ("g", true)
        }
    }

    var menuKeyLabel: String {
        (menuKey.shift ? "⇧" : "") + String(menuKey.character).uppercased()
    }
}
