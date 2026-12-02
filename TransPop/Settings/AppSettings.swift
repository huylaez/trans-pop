import Foundation
import Observation

/// The settings a translation needs, as a value (safe to hand to async work).
nonisolated struct TranslationPreferences: Hashable, Sendable {
    var source: SourceLanguage = .auto
    var target: Language = .vietnamese
    var engine: TranslationEngineKind = .google
    var dictionaryEngine: DictionaryEngineKind = .google
    var fallbackEnabled = true

    /// The same settings translating into `language` from whatever the text is in
    /// (the action menu's "Translate to…").
    func into(_ language: Language) -> TranslationPreferences {
        var preferences = self
        preferences.source = .auto
        preferences.target = language
        return preferences
    }

    /// Setting "Translate from": picking the target language swaps the two.
    mutating func setSource(_ newSource: SourceLanguage) {
        if case .language(let language) = newSource, language == target {
            target = source.language ?? Language.allCases.first { $0 != language }!
        }
        source = newSource
    }

    /// Setting "Translate into": picking the source language swaps the two.
    mutating func setTarget(_ newTarget: Language) {
        if source == .language(newTarget) {
            source = .language(target)
        }
        target = newTarget
    }
}

/// User settings, persisted in `UserDefaults`.
@Observable
final class AppSettings {
    private(set) var preferences: TranslationPreferences {
        didSet { save() }
    }

    /// Shown under the engine picker after Apple was switched back to Google (not persisted).
    var engineNote: String?

    /// The global hotkeys (persisted by `ShortcutStore`).
    var shortcuts: [HotKeyAction: Shortcut]

    @ObservationIgnored private let defaults: UserDefaults

    private enum Key {
        static let source = "translation.source"
        static let target = "translation.target"
        /// Removed with Reverse (plan 2); deleted from old installs at launch.
        static let removedReverse = "translation.reverse"
        static let engine = "translation.engine"
        static let dictionaryEngine = "dictionary.engine"
        static let fallback = "translation.fallback"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var preferences = TranslationPreferences()
        if let source = defaults.string(forKey: Key.source) { preferences.source = SourceLanguage(storageValue: source) }
        if let target = defaults.string(forKey: Key.target).flatMap(Language.init(code:)) { preferences.target = target }
        if preferences.source == .language(preferences.target) { preferences.source = .auto }
        defaults.removeObject(forKey: Key.removedReverse)
        if let engine = defaults.string(forKey: Key.engine).flatMap(TranslationEngineKind.init(rawValue:)) { preferences.engine = engine }
        if let dictionary = defaults.string(forKey: Key.dictionaryEngine).flatMap(DictionaryEngineKind.init(rawValue:)) {
            preferences.dictionaryEngine = dictionary
        }
        if defaults.object(forKey: Key.fallback) != nil { preferences.fallbackEnabled = defaults.bool(forKey: Key.fallback) }
        self.preferences = preferences
        let store = ShortcutStore(defaults: defaults)
        self.shortcuts = Dictionary(uniqueKeysWithValues: HotKeyAction.allCases.map { ($0, store.load($0)) })
    }

    func shortcut(for action: HotKeyAction) -> Shortcut {
        shortcuts[action] ?? action.defaultShortcut
    }

    func setSource(_ source: SourceLanguage) { preferences.setSource(source) }
    func setTarget(_ target: Language) { preferences.setTarget(target) }
    func setFallbackEnabled(_ enabled: Bool) { preferences.fallbackEnabled = enabled }
    func setDictionaryEngine(_ engine: DictionaryEngineKind) { preferences.dictionaryEngine = engine }

    func setEngine(_ engine: TranslationEngineKind) {
        preferences.engine = engine
        engineNote = nil
    }

    /// Called when Apple is selected but not available for the current languages.
    func fallBackToGoogle(reason: String) {
        guard preferences.engine == .apple else { return }
        preferences.engine = .google
        engineNote = reason
    }

    private func save() {
        defaults.set(preferences.source.storageValue, forKey: Key.source)
        defaults.set(preferences.target.rawValue, forKey: Key.target)
        defaults.set(preferences.engine.rawValue, forKey: Key.engine)
        defaults.set(preferences.dictionaryEngine.rawValue, forKey: Key.dictionaryEngine)
        defaults.set(preferences.fallbackEnabled, forKey: Key.fallback)
    }
}
