import AppKit
import Testing
@testable import TransPop

@MainActor
struct PasteboardPasteTests {
    private func makePasteboard() -> NSPasteboard {
        NSPasteboard(name: NSPasteboard.Name("TransPopTests-\(UUID().uuidString)"))
    }

    @Test func pastesTheTextThenPutsTheClipboardBack() async {
        let pasteboard = makePasteboard()
        pasteboard.clearContents()
        pasteboard.setString("the user's clipboard", forType: .string)
        var seenByTheApp: String?
        let pasted = await PasteboardGuard(pasteboard: pasteboard).paste("corrected text", settle: .milliseconds(10)) {
            seenByTheApp = pasteboard.string(forType: .string)
        }
        #expect(pasted)
        #expect(seenByTheApp == "corrected text")
        #expect(pasteboard.string(forType: .string) == "the user's clipboard")
    }

    @Test func aFailedPasteRestoresAtOnce() async {
        struct Failure: Error {}
        let pasteboard = makePasteboard()
        pasteboard.clearContents()
        pasteboard.setString("keep me", forType: .string)
        let pasted = await PasteboardGuard(pasteboard: pasteboard).paste("x", settle: .milliseconds(10)) { throw Failure() }
        #expect(!pasted)
        #expect(pasteboard.string(forType: .string) == "keep me")
    }

    @Test func somethingWrittenMeanwhileIsLeftAlone() async {
        let pasteboard = makePasteboard()
        pasteboard.clearContents()
        pasteboard.setString("old", forType: .string)
        _ = await PasteboardGuard(pasteboard: pasteboard).paste("x", settle: .milliseconds(10)) {
            pasteboard.clearContents()
            pasteboard.setString("a screenshot tool wrote this", forType: .string)
        }
        #expect(pasteboard.string(forType: .string) == "a screenshot tool wrote this")
    }
}

struct EditMenuActionTests {
    @Test func copyAndPasteLookForTheirSelectorAndKey() {
        #expect(EditMenuAction.copy.selector == "copy:" && EditMenuAction.copy.key == "C")
        #expect(EditMenuAction.paste.selector == "paste:" && EditMenuAction.paste.key == "V")
    }
}

struct SelectionTargetTests {
    @Test func sameSelectionIgnoresSurroundingWhitespaceOnly() {
        #expect(SelectionTarget.sameSelection("She go home.\n", "She go home."))
        #expect(!SelectionTarget.sameSelection("She go home.", "She goes home."))
        #expect(!SelectionTarget.sameSelection(nil, "She go home."))
        // An input box with nothing selected doesn't match text selected elsewhere.
        #expect(!SelectionTarget.sameSelection("", "text selected in a message"))
        #expect(!SelectionTarget.sameSelection("  ", "  "))
    }
}

@MainActor
struct WaitForMatchTests {
    @Test func returnsAsSoonAsTheSelectionIsBack() async {
        var calls = 0
        let mismatch = await SelectionReplacer.waitForMatch(timeout: .milliseconds(500), interval: .milliseconds(5)) {
            calls += 1
            return calls < 3 ? "no focused element now" : nil
        }
        #expect(mismatch == nil)
        #expect(calls == 3)
    }

    @Test func givesUpAfterTheTimeoutWithTheLastMismatch() async {
        let clock = ContinuousClock()
        let started = clock.now
        let mismatch = await SelectionReplacer.waitForMatch(timeout: .milliseconds(50), interval: .milliseconds(5)) {
            "selected text differs"
        }
        #expect(mismatch == "selected text differs")
        #expect(clock.now - started >= .milliseconds(50))
    }
}
