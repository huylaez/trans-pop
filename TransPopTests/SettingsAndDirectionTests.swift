import Foundation
import Testing
@testable import TransPop

struct LanguageTests {
    @Test func mapsGoogleAndAppleCodes() {
        #expect(Language(code: "en") == .english)
        #expect(Language(code: "en-US") == .english)
        #expect(Language(code: "zh-CN") == .chineseSimplified)
        #expect(Language(code: "zh-Hans") == .chineseSimplified)
        #expect(Language(code: "zh-TW") == .chineseTraditional)
        #expect(Language(code: "zh-Hant") == .chineseTraditional)
        #expect(Language(code: "de") == .german)
        #expect(Language(code: "he") == .hebrew)
        #expect(Language(code: "iw") == .hebrew)
        #expect(Language(code: "nb") == .norwegian)
        #expect(Language(code: "fil") == .filipino)
        #expect(Language(code: "xx") == nil)
        #expect(Language.chineseSimplified.appleIdentifier == "zh-Hans")
        #expect(Language.hebrew.appleIdentifier == "he")
    }

    @Test func everyLanguageMapsBackFromItsOwnCodes() {
        for language in Language.allCases {
            #expect(Language(code: language.googleCode) == language)
            #expect(Language(code: language.appleIdentifier) == language)
        }
    }

    @Test func searchMatchesEnglishNativeNameAndCodeIgnoringAccents() {
        #expect(Language.vietnamese.matches("viet"))
        #expect(Language.vietnamese.matches("tieng viet"))
        #expect(Language.japanese.matches("日本"))
        #expect(Language.german.matches("DE"))
        #expect(!Language.german.matches("vietnam"))
        #expect(Language.english.matches(""))
    }

    @Test func pickerListIsSortedByName() {
        let names = Language.sortedByName.map(\.displayName)
        #expect(names == names.sorted())
        #expect(Language.allCases.count >= 30)
    }

    @Test func sourceLanguageRoundTripsThroughStorage() {
        #expect(SourceLanguage(storageValue: "auto") == .auto)
        #expect(SourceLanguage(storageValue: "ja") == .language(.japanese))
        #expect(SourceLanguage(storageValue: "xx") == .auto)
    }
}

struct TranslationPreferencesTests {
    @Test func pickingTheTargetAsSourceSwapsThem() {
        var preferences = TranslationPreferences(source: .language(.english), target: .vietnamese)
        preferences.setSource(.language(.vietnamese))
        #expect(preferences.source == .language(.vietnamese))
        #expect(preferences.target == .english)
    }

    @Test func pickingTheTargetAsSourceFromDetectPicksAnotherTarget() {
        var preferences = TranslationPreferences(source: .auto, target: .vietnamese)
        preferences.setSource(.language(.vietnamese))
        #expect(preferences.source == .language(.vietnamese))
        #expect(preferences.target != .vietnamese)
    }

    @Test func pickingTheSourceAsTargetSwapsThem() {
        var preferences = TranslationPreferences(source: .language(.english), target: .vietnamese)
        preferences.setTarget(.english)
        #expect(preferences.source == .language(.vietnamese))
        #expect(preferences.target == .english)
    }

    @Test func reverseIsInactiveWithDetectLanguage() {
        #expect(!TranslationPreferences(source: .auto, reverse: true).isReverseActive)
        #expect(TranslationPreferences(source: .language(.english), reverse: true).isReverseActive)
    }

    @Test func settingsPersistAndKeepDefaults() {
        let defaults = UserDefaults(suiteName: "TransPopTests-\(UUID().uuidString)")!
        let first = AppSettings(defaults: defaults)
        #expect(first.preferences == TranslationPreferences())
        first.setSource(.language(.english))
        first.setReverse(true)
        first.setEngine(.apple)
        first.setFallbackEnabled(false)

        let second = AppSettings(defaults: defaults)
        #expect(second.preferences.source == .language(.english))
        #expect(second.preferences.reverse)
        #expect(second.preferences.engine == .apple)
        #expect(!second.preferences.fallbackEnabled)
    }

    @Test func fallingBackToGoogleLeavesANote() {
        let settings = AppSettings(defaults: UserDefaults(suiteName: "TransPopTests-\(UUID().uuidString)")!)
        settings.setEngine(.apple)
        settings.fallBackToGoogle(reason: "not installed")
        #expect(settings.preferences.engine == .google)
        #expect(settings.engineNote == "not installed")
        settings.setEngine(.apple)
        #expect(settings.engineNote == nil)
    }
}

struct DirectionResolverTests {
    private let enToVi = TranslationPreferences(source: .language(.english), target: .vietnamese, reverse: true)

    @Test func reverseOffUsesTheSettingsAsIs() {
        let plan = DirectionResolver.plan(for: TranslationPreferences(source: .language(.english), target: .vietnamese), detected: .vietnamese)
        #expect(plan == .init(source: "en", target: .vietnamese, reverseCheck: nil))
    }

    @Test func detectLanguageIgnoresReverse() {
        let plan = DirectionResolver.plan(for: TranslationPreferences(source: .auto, target: .vietnamese, reverse: true), detected: .vietnamese)
        #expect(plan == .init(source: "auto", target: .vietnamese, reverseCheck: nil))
    }

    @Test func reverseOnAndTextInTargetLanguageFlips() {
        #expect(DirectionResolver.plan(for: enToVi, detected: .vietnamese) == .init(source: "vi", target: .english, reverseCheck: nil))
    }

    @Test func reverseOnAndTextInAnotherLanguageKeepsDirection() {
        #expect(DirectionResolver.plan(for: enToVi, detected: .english) == .init(source: "en", target: .vietnamese, reverseCheck: nil))
        #expect(DirectionResolver.plan(for: enToVi, detected: .french) == .init(source: "en", target: .vietnamese, reverseCheck: nil))
    }

    @Test func reverseOnAndUnknownLanguageAsksGoogle() {
        let plan = DirectionResolver.plan(for: enToVi, detected: nil)
        #expect(plan == .init(source: "auto", target: .vietnamese, reverseCheck: .init(from: .vietnamese, to: .english)))
    }
}
