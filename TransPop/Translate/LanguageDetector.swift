import NaturalLanguage

protocol LanguageDetecting {
    /// The text's language when the detection is confident, else nil.
    func detect(_ text: String) -> Language?
    /// The most likely language among `candidates`, even when not confident.
    func bestGuess(_ text: String, among candidates: [Language]) -> Language?
}

/// On-device language detection (`NLLanguageRecognizer`).
struct LanguageDetector: LanguageDetecting {
    static let minimumConfidence = 0.8

    func detect(_ text: String) -> Language? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let (language, confidence) = recognizer.languageHypotheses(withMaximum: 1).first,
              confidence >= Self.minimumConfidence,
              Self.isLongEnough(text, for: language) else { return nil }
        return Language(code: language.rawValue)
    }

    func bestGuess(_ text: String, among candidates: [Language]) -> Language? {
        guard !candidates.isEmpty else { return nil }
        if candidates.count == 1 { return candidates[0] }
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = candidates.map { NLLanguage($0.appleIdentifier) }
        recognizer.processString(text)
        return recognizer.dominantLanguage.flatMap { Language(code: $0.rawValue) } ?? candidates.first
    }

    /// A single word is only trusted when its script or diacritics give the language away.
    private static func isLongEnough(_ text: String, for language: NLLanguage) -> Bool {
        let words = text.split(whereSeparator: \.isWhitespace)
        if words.count >= 2 { return true }
        // Latin-script words without diacritics ("run", "chat") are ambiguous.
        return text.unicodeScalars.contains { $0.value > 0x7F }
    }
}
