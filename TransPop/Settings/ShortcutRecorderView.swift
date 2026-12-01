import AppKit
import SwiftUI

/// Click to record a new global shortcut; Esc cancels. A reset button restores the default,
/// so there is always a working shortcut.
struct ShortcutRecorderView: View {
    let shortcut: Shortcut
    let defaultShortcut: Shortcut
    /// Applies a new shortcut; returns an error message when it can't be used.
    let onChange: (Shortcut) -> String?
    /// Called when recording starts / ends, so the current hotkey can be paused meanwhile.
    let onRecordingChange: (Bool) -> Void

    @State private var isRecording = false
    @State private var monitor: Any?
    @State private var message: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 6) {
                Button(action: startRecording) {
                    Text(isRecording ? "Type shortcut…" : shortcut.displayString)
                        .font(.system(size: 13))
                        .foregroundStyle(isRecording ? .secondary : .primary)
                        .frame(minWidth: 90)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Shortcut \(shortcut.displayString). Click to record a new one.")

                if shortcut != defaultShortcut {
                    Button {
                        message = onChange(defaultShortcut)
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(.borderless)
                    .help("Reset to \(defaultShortcut.displayString)")
                    .accessibilityLabel("Reset shortcut to \(defaultShortcut.displayString)")
                }
            }
            if let message {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
            }
        }
        .onDisappear(perform: stopRecording)
    }

    private func startRecording() {
        guard !isRecording else { return }
        isRecording = true
        message = nil
        onRecordingChange(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            handle(event)
            return nil
        }
    }

    private func handle(_ event: NSEvent) {
        if event.keyCode == 53 { // Esc
            stopRecording()
            return
        }
        let candidate = Shortcut(keyCode: UInt32(event.keyCode), modifiers: event.modifierFlags)
        guard candidate.isValid else {
            message = "Use at least one of ⌃, ⌥ or ⌘."
            return
        }
        stopRecording()
        message = onChange(candidate)
    }

    private func stopRecording() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        if isRecording {
            isRecording = false
            onRecordingChange(false)
        }
    }
}
