import Foundation
import Testing
@testable import TransPop

struct ActionMenuModelTests {
    private let returnKey: UInt16 = 36, upKey: UInt16 = 126, downKey: UInt16 = 125, letterKey: UInt16 = 0

    @Test func withASelectionEverythingIsEnabledAndTheFirstItemHighlighted() {
        let model = ActionMenuModel(hasSelection: true, translateTitle: "Translate to Vietnamese")
        #expect(model.items.map { $0.action } == [.translateSelection, .translateTo, .fixGrammar, .polish, .translateArea, .fixGrammarArea])
        #expect(model.items.allSatisfy { $0.isEnabled })
        #expect(model.items[0].title == "Translate to Vietnamese")
        #expect(model.highlightedAction == .translateSelection)
        #expect(model.hint == nil)
        #expect(model.areaStart == 4)
    }

    @Test func withoutASelectionOnlyScreenAreaItemsWork() {
        let model = ActionMenuModel(hasSelection: false, translateTitle: "Translate to Vietnamese")
        #expect(model.hint == "No text selected")
        #expect(model.items.filter { $0.isEnabled }.map { $0.action } == [.translateArea, .fixGrammarArea])
        #expect(model.highlightedAction == .translateArea)
        #expect(model.command(keyCode: letterKey, characters: "g", shift: false) == .ignore)
        #expect(model.command(keyCode: letterKey, characters: "G", shift: true) == .run(.fixGrammarArea))
    }

    @Test func keysMatchTheHotkeysWithShiftForScreenAreas() {
        let model = ActionMenuModel(hasSelection: true, translateTitle: "x")
        #expect(model.command(keyCode: letterKey, characters: "d", shift: false) == .run(.translateSelection))
        #expect(model.command(keyCode: letterKey, characters: "D", shift: true) == .run(.translateArea))
        #expect(model.command(keyCode: letterKey, characters: "g", shift: false) == .run(.fixGrammar))
        #expect(model.command(keyCode: letterKey, characters: "p", shift: false) == .run(.polish))
        #expect(model.command(keyCode: letterKey, characters: "l", shift: false) == .run(.translateTo))
        #expect(model.command(keyCode: letterKey, characters: "x", shift: false) == .ignore)
        #expect(model.command(keyCode: returnKey, characters: "\r", shift: false) == .runHighlighted)
        #expect(model.command(keyCode: upKey, characters: nil, shift: false) == .moveUp)
        #expect(model.command(keyCode: downKey, characters: nil, shift: false) == .moveDown)
    }

    @Test func arrowsSkipDimmedItemsAndStopAtTheEnds() {
        var model = ActionMenuModel(hasSelection: false, translateTitle: "x")
        model.moveHighlight(by: -1)
        #expect(model.highlightedAction == .translateArea)
        model.moveHighlight(by: 1)
        #expect(model.highlightedAction == .fixGrammarArea)
        model.moveHighlight(by: 1)
        #expect(model.highlightedAction == .fixGrammarArea)

        var full = ActionMenuModel(hasSelection: true, translateTitle: "x")
        full.moveHighlight(by: 1)
        #expect(full.highlightedAction == .translateTo)
        full.highlight(0)
        #expect(full.highlightedAction == .translateSelection)
        full.highlight(.polish)
        #expect(full.highlightedAction == .polish)
    }

    @Test func keyLabels() {
        #expect(AppAction.translateSelection.menuKeyLabel == "D")
        #expect(AppAction.fixGrammarArea.menuKeyLabel == "⇧G")
    }
}

@MainActor
struct ActionMenuTitleTests {
    @Test func translateItemNamesTheTarget() {
        var preferences = TranslationPreferences()
        preferences.target = .vietnamese
        #expect(AppDelegate.translateTitle(for: preferences) == "Translate to Vietnamese")
    }

    @Test func actionMenuHotkeyDefaultsToOptionE() {
        #expect(HotKeyAction.actionMenu.defaultShortcut.displayString == "⌥E")
        #expect(HotKeyAction.actionMenu.fallbackShortcut.displayString == "⌃⌥E")
        #expect(HotKeyAction.actionMenu.title == "Action menu")
    }
}

@MainActor
struct LanguageChooserTests {
    @Test func recentLanguagesComeFirstAndTheLatestIsHighlighted() {
        let chooser = LanguageChooser(recents: [.english, .japanese])
        #expect(chooser.sections.map { $0.title } == ["Recent", "All languages"])
        #expect(chooser.highlightedLanguage == .english)
        chooser.moveHighlight(by: 1)
        #expect(chooser.highlightedLanguage == .japanese)
    }

    @Test func searchFiltersAndResetsTheHighlight() {
        let chooser = LanguageChooser(recents: [.english])
        chooser.moveHighlight(by: 3)
        chooser.query = "tieng"
        #expect(chooser.rows == [.vietnamese])
        #expect(chooser.highlightedLanguage == .vietnamese)
        chooser.query = "klingon"
        #expect(chooser.rows.isEmpty)
        #expect(chooser.highlightedLanguage == nil)
    }

    @Test func withoutRecentsTheListStartsAtTheTop() {
        let chooser = LanguageChooser(recents: [])
        #expect(chooser.sections.count == 1)
        #expect(chooser.highlightedLanguage == Language.sortedByName.first)
        chooser.moveHighlight(by: -1)
        #expect(chooser.highlightedLanguage == Language.sortedByName.first)
    }
}

struct RecentLanguagesTests {
    @Test func keepsTheLastThreeMostRecentFirst() {
        let recents = RecentLanguages(defaults: UserDefaults(suiteName: "TransPopTests-\(UUID().uuidString)")!)
        recents.add(.english)
        recents.add(.japanese)
        recents.add(.french)
        recents.add(.english)
        #expect(recents.languages == [.english, .french, .japanese])
        recents.add(.korean)
        #expect(recents.languages == [.korean, .english, .french])
    }
}
