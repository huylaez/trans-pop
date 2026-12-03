import Foundation

/// The answer must be in the input's language: catches a model that translated the text.
/// Skipped when the input's language isn't clear (short or unaccented text), so a guess can't
/// reject a good answer.
struct SameLanguageRule: OutputRule {
    var detector: LanguageDetecting = LanguageDetector()

    func failure(input: String, output: String) -> OutputFailure? {
        guard let inputLanguage = detector.detect(input),
              let outputLanguage = detector.detect(output),
              inputLanguage != outputLanguage else { return nil }
        return .otherLanguage
    }
}
