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
    let cache: TranslationCache?

    init(
        google: Translator = GoogleGtxTranslator(),
        apple: AppleTranslating = AppleTranslator(),
        detector: LanguageDetecting = LanguageDetector(),
        cache: TranslationCache? = TranslationCache()
    ) {
        self.google = google
        self.apple = apple
        self.detector = detector
        self.cache = cache
    }

    /// Returns a cached result for the same text and settings when there is one.
    func translate(_ text: String, preferences: TranslationPreferences) async throws -> TranslationOutcome {
        let key = TranslationCache.Key(text: text, preferences: preferences)
        if let cached = cache?.value(for: key) {
            return cached
        }
        let outcome = try await translateUncached(text, preferences: preferences)
        if Self.isCacheable(outcome, text: text) {
            cache?.insert(outcome, for: key)
        }
        return outcome
    }

    /// Fallback answers aren't cached, so the primary engine is tried again next time; neither are
    /// single words whose dictionary data didn't arrive (it may have been a temporary failure).
    static func isCacheable(_ outcome: TranslationOutcome, text: String) -> Bool {
        if outcome.usedFallback { return false }
        if GoogleGtxTranslator.isSingleWord(text), outcome.translation.word == nil { return false }
        return true
    }

    private func translateUncached(_ text: String, preferences: TranslationPreferences) async throws -> TranslationOutcome {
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

        // Detect first and check only that pair; scan every installed source only when unsure.
        if let detected = detector.detect(text) {
            if detected == into { return (into, into) }
            guard await apple.availability(from: detected, to: into) == .installed else {
                throw TranslationError.engineUnavailable
            }
            return (detected, into)
        }
        let installed = await apple.installedSources(into: into)
        guard let guess = detector.bestGuess(text, among: installed) else {
            throw TranslationError.engineUnavailable
        }
        return (guess, into)
    }
}
