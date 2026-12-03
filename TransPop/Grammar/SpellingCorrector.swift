import AppKit

protocol SpellingChecking {
    func supports(_ language: Language) -> Bool
    /// The text with every confident spelling fix applied. Misspelled words without a confident
    /// fix are left as they are.
    func correct(_ text: String, language: Language?) -> String
}

/// The fallback when no language model can be used: spelling only, with `NSSpellChecker`
/// (its grammar checking finds nothing in practice, see plans/action-menu.md → Research).
struct SpellingCorrector: SpellingChecking {
    private var checker: NSSpellChecker { .shared }

    func supports(_ language: Language) -> Bool {
        spellLanguage(for: language) != nil
    }

    func correct(_ text: String, language: Language?) -> String {
        let spellLanguage = language.flatMap(spellLanguage(for:))
        let nsText = text as NSString
        var replacements: [(NSRange, String)] = []
        var location = 0
        while location < nsText.length {
            let range = checker.checkSpelling(of: text, startingAt: location, language: spellLanguage,
                                              wrap: false, inSpellDocumentWithTag: 0, wordCount: nil)
            guard range.location != NSNotFound, range.length > 0 else { break }
            if let fix = checker.correction(forWordRange: range, in: text,
                                            language: spellLanguage ?? checker.language(),
                                            inSpellDocumentWithTag: 0),
               fix != nsText.substring(with: range) {
                replacements.append((range, fix))
            }
            location = range.location + range.length
        }
        let result = NSMutableString(string: text)
        for (range, fix) in replacements.reversed() {
            result.replaceCharacters(in: range, with: fix)
        }
        return result as String
    }

    /// The spell checker's identifier for the language ("en", "vi", "pt_BR"…), if it has one.
    private func spellLanguage(for language: Language) -> String? {
        let available = checker.availableLanguages
        let code = language.localeLanguage.languageCode?.identifier ?? language.appleIdentifier
        if available.contains(language.appleIdentifier) { return language.appleIdentifier }
        if available.contains(code) { return code }
        return available.first { $0.hasPrefix(code + "_") || $0.hasPrefix(code + "-") }
    }
}
