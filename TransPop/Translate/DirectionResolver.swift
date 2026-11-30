/// Picks `(sl, tl)` for a request from From / Into / Reverse (see DESIGN.md, "Direction rules").
nonisolated enum DirectionResolver {
    struct Plan: Equatable {
        /// Source code for Google ("auto" or a language code).
        var source: String
        var target: Language
        /// Reverse is on but the language was unknown: if Google reports the text is in
        /// `reverseCheck.from`, translate again from it into `reverseCheck.to`.
        var reverseCheck: ReverseCheck?
    }

    struct ReverseCheck: Equatable {
        var from: Language
        var to: Language
    }

    /// - Parameter detected: The confidently detected language; only consulted when Reverse is active.
    static func plan(for preferences: TranslationPreferences, detected: Language?) -> Plan {
        guard preferences.isReverseActive, let from = preferences.source.language else {
            return Plan(source: preferences.source.googleCode, target: preferences.target, reverseCheck: nil)
        }
        let into = preferences.target
        switch detected {
        case into?:
            return Plan(source: into.googleCode, target: from, reverseCheck: nil)
        case .some:
            return Plan(source: from.googleCode, target: into, reverseCheck: nil)
        case nil:
            // A concrete `sl` would make Google echo it back in `src`, hiding the real language.
            return Plan(source: "auto", target: into, reverseCheck: ReverseCheck(from: into, to: from))
        }
    }
}
