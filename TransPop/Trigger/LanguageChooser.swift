import Foundation
import Observation

/// The "Translate to…" list's state: the search text, the rows it shows, and the highlighted row.
/// The most recent language starts highlighted, so ⌥E L Return repeats the last target.
@Observable
final class LanguageChooser {
    struct Section: Equatable {
        var title: String?
        var languages: [Language]
    }

    var query = "" {
        didSet { highlighted = 0 }
    }
    let recents: [Language]
    private(set) var highlighted = 0

    init(recents: [Language]) {
        self.recents = recents
    }

    /// Without a query: the recent languages, then all of them. With one: the matches (English
    /// name, own name or code, ignoring case and accents).
    var sections: [Section] {
        guard query.isEmpty else {
            return [Section(title: nil, languages: Language.sortedByName.filter { $0.matches(query) })]
        }
        guard !recents.isEmpty else { return [Section(title: nil, languages: Language.sortedByName)] }
        return [Section(title: "Recent", languages: recents), Section(title: "All languages", languages: Language.sortedByName)]
    }

    /// Every row in order (a recent language appears twice: in Recent and in the full list).
    var rows: [Language] { sections.flatMap(\.languages) }

    var highlightedLanguage: Language? {
        let rows = rows
        return rows.indices.contains(highlighted) ? rows[highlighted] : nil
    }

    func moveHighlight(by step: Int) {
        let count = rows.count
        guard count > 0 else { return }
        highlighted = min(max(highlighted + step, 0), count - 1)
    }

    func highlight(_ index: Int) {
        if rows.indices.contains(index) { highlighted = index }
    }
}

extension LanguageChooser: Equatable {
    /// One list is shown at a time; identity is enough for the popup's state comparison.
    static func == (lhs: LanguageChooser, rhs: LanguageChooser) -> Bool { lhs === rhs }
}
