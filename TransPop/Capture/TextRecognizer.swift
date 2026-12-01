import CoreGraphics
import Foundation
import Vision

enum TextRecognitionError: LocalizedError, Equatable {
    case unsupportedLanguage(Language)

    var errorDescription: String? {
        switch self {
        case .unsupportedLanguage(let language):
            "Text in \(language.displayName) can't be read from the screen. Set “Translate from” to Detect language or another language."
        }
    }
}

/// Reads text in an image on the Mac with Vision's document recognizer, which returns paragraphs in
/// reading order with their lines already joined (with spaces, or without for Chinese and Japanese).
nonisolated enum TextRecognizer {
    /// Returns the paragraphs separated by blank lines, or an empty string when there is no text.
    /// Waits for `ModelWarmUp` first; cancelling stops the wait and this request, not the warm-up.
    static func recognize(_ image: CGImage, preferences: TranslationPreferences) async throws -> String {
        await ModelWarmUp.shared.waitUntilDone()
        try Task.checkCancellation()

        var request = RecognizeDocumentsRequest()
        request.textRecognitionOptions.useLanguageCorrection = true
        if let languages = try recognitionLanguages(for: preferences, supported: supportedLanguages) {
            request.textRecognitionOptions.recognitionLanguages = languages
            request.textRecognitionOptions.automaticallyDetectLanguage = false
        } else {
            request.textRecognitionOptions.automaticallyDetectLanguage = true
        }

        let documents = try await request.perform(on: image)
        return documents
            .flatMap { observation in
                let paragraphs = observation.document.paragraphs.map(\.transcript)
                return paragraphs.isEmpty ? [observation.document.text.transcript] : paragraphs
            }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    static var supportedLanguages: [Locale.Language] {
        RecognizeTextRequest().supportedRecognitionLanguages
    }

    /// The languages to read, or nil to let Vision detect them ("Translate from" is Detect language).
    /// With Reverse on, text may be in either language, so both are read.
    static func recognitionLanguages(for preferences: TranslationPreferences, supported: [Locale.Language]) throws -> [Locale.Language]? {
        guard let source = preferences.source.language else { return nil }
        guard let sourceLanguage = match(source, in: supported) else {
            throw TextRecognitionError.unsupportedLanguage(source)
        }
        var languages = [sourceLanguage]
        if preferences.isReverseActive, let target = match(preferences.target, in: supported) {
            languages.append(target)
        }
        return languages
    }

    /// Vision's entry for `language`, compared by language code and script (regions differ, e.g. "vi-VT").
    static func match(_ language: Language, in supported: [Locale.Language]) -> Locale.Language? {
        let wanted = Locale.Language(identifier: language.appleIdentifier)
        return supported.first {
            $0.languageCode == wanted.languageCode && script(of: $0) == script(of: wanted)
        }
    }

    /// The script, filled in when the identifier leaves it out ("zh-Hans" → Hans, "vi" → Latn).
    private static func script(of language: Locale.Language) -> Locale.Script? {
        Locale.Language(identifier: language.maximalIdentifier).script
    }
}
