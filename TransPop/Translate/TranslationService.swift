import Foundation

/// What a translation produced, and which engine produced it.
struct TranslationOutcome {
    var translation: Translation
    var engine: TranslationEngineKind
    /// True when the primary engine failed and the other one answered.
    var usedFallback: Bool
}

/// Resolves the direction, runs the chosen engine, falls back to the other one on failure, and
/// adds dictionary data for single words (see DESIGN.md, "Engines" and "Direction rules").
struct TranslationService {
    let google: Translator
    let apple: AppleTranslating
    let detector: LanguageDetecting

    init(
        google: Translator = GoogleGtxTranslator(),
        apple: AppleTranslating = AppleTranslator(),
        detector: LanguageDetecting = LanguageDetector()
    ) {
        self.google = google
        self.apple = apple
        self.detector = detector
    }

    func translate(_ text: String, preferences: TranslationPreferences) async throws -> TranslationOutcome {
        let primary = preferences.engine
        do {
            return TranslationOutcome(translation: try await run(primary, text, preferences), engine: primary, usedFallback: false)
        } catch is CancellationError {
            throw CancellationError()
        } catch let primaryError {
            guard preferences.fallbackEnabled else { throw primaryError }
            do {
                let translation = try await run(primary.other, text, preferences)
                return TranslationOutcome(translation: translation, engine: primary.other, usedFallback: true)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw primaryError
            }
        }
    }

    private func run(_ engine: TranslationEngineKind, _ text: String, _ preferences: TranslationPreferences) async throws -> Translation {
        switch engine {
        case .google: try await translateWithGoogle(text, preferences)
        case .apple: try await translateWithApple(text, preferences)
        }
    }

    // MARK: - Google

    /// Google returns dictionary data in the same response, so nothing else is needed for words.
    private func translateWithGoogle(_ text: String, _ preferences: TranslationPreferences) async throws -> Translation {
        let detected = preferences.isReverseActive ? detector.detect(text) : nil
        let plan = DirectionResolver.plan(for: preferences, detected: detected)
        let translation = try await google.translate(text, from: plan.source, to: plan.target.googleCode)

        if let check = plan.reverseCheck,
           let reported = translation.detectedSource.flatMap(Language.init(code:)),
           reported == check.from {
            return try await google.translate(text, from: check.from.googleCode, to: check.to.googleCode)
        }
        return translation
    }

    // MARK: - Apple

    private func translateWithApple(_ text: String, _ preferences: TranslationPreferences) async throws -> Translation {
        let (source, target) = try await appleDirection(for: text, preferences)
        if source == target {
            // Already in the target language; there is nothing to translate.
            return Translation(text: text, detectedSource: source.googleCode, word: nil)
        }

        // Dictionary data comes from the dictionary engine, in parallel with the Apple translation.
        let dictionaryTask: Task<WordInfo?, Never>? = GoogleGtxTranslator.isSingleWord(text)
            ? Task { [google] in
                try? await google.translate(text, from: source.googleCode, to: target.googleCode).word
            }
            : nil

        do {
            var translation = try await apple.translate(text, from: source, to: target)
            translation.word = await dictionaryTask?.value
            return translation
        } catch {
            dictionaryTask?.cancel()
            throw error
        }
    }

    /// Apple needs a concrete source language with an installed pack.
    private func appleDirection(for text: String, _ preferences: TranslationPreferences) async throws -> (Language, Language) {
        let into = preferences.target
        if let from = preferences.source.language {
            guard preferences.reverse else { return (from, into) }
            let detected = detector.detect(text) ?? detector.bestGuess(text, among: [from, into])
            return detected == into ? (into, from) : (from, into)
        }

        let installed = await apple.installedSources(into: into)
        let detected = detector.detect(text)
        if detected == into { return (into, into) }
        if let detected, installed.contains(detected) { return (detected, into) }
        if detected == nil, let guess = detector.bestGuess(text, among: installed) { return (guess, into) }
        throw TranslationError.engineUnavailable
    }
}
