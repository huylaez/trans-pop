import Carbon.HIToolbox
import CoreGraphics

/// Last-resort copy: posts a synthesized ⌘C keystroke.
struct KeyCopyAction {
    /// Waits (up to `timeout`) until the user has released ⌃ ⌥ ⇧, so they don't mix into the fake ⌘C.
    func waitForModifierRelease(timeout: Duration = .milliseconds(300)) async {
        let heldMask: CGEventFlags = [.maskControl, .maskAlternate, .maskShift]
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while clock.now < deadline {
            let flags = CGEventSource.flagsState(.combinedSessionState)
            if flags.intersection(heldMask).isEmpty { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    /// Posts ⌘C with explicit flags so physically held keys are not inherited.
    func postCommandC() {
        let source = CGEventSource(stateID: .privateState)
        let keyCode = CGKeyCode(kVK_ANSI_C)
        for keyDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: keyDown) else { continue }
            event.flags = .maskCommand
            event.post(tap: .cghidEventTap)
        }
    }
}
