import Foundation

/// The last languages picked in "Translate to…", most recent first (persisted).
final class RecentLanguages {
    static let limit = 3
    private static let key = "translateTo.recent"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var languages: [Language] {
        (defaults.stringArray(forKey: Self.key) ?? []).compactMap(Language.init(code:)).prefix(Self.limit).map { $0 }
    }

    func add(_ language: Language) {
        let updated = [language] + languages.filter { $0 != language }
        defaults.set(updated.prefix(Self.limit).map(\.rawValue), forKey: Self.key)
    }
}
