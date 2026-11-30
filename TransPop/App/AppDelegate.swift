import AppKit
import OSLog

@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let delegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    private let logger = Logger(subsystem: "local.transpop.TransPop", category: "app")
    private let shortcutStore = ShortcutStore()
    private let settings = AppSettings()
    private var statusMenu: StatusMenuController?
    private let textGrabber: TextGrabber = SelectedTextGrabber()
    private let translator: Translator = GoogleGtxTranslator()
    private let apple = AppleTranslator()
    private lazy var service = TranslationService(google: translator, apple: apple)
    private let popup = PopupController()
    private let settingsWindow = SettingsWindowController()
    private var currentTask: Task<Void, Never>?

    private var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The app is the test host; don't grab the hotkey or add a menu bar icon during tests.
        guard !isRunningUnitTests else { return }
        let statusMenu = StatusMenuController(
            onTranslate: { [weak self] in self?.translateSelection(source: "menu") },
            onSettings: { [weak self] in self?.openSettings() }
        )
        self.statusMenu = statusMenu
        registerHotKey()

        #if DEBUG
        // `--selftest-service <text>` translates through TranslationService with the saved settings
        // (override one with e.g. `-translation.engine apple`), to measure a full translation.
        if let index = CommandLine.arguments.firstIndex(of: "--selftest-service"),
           CommandLine.arguments.indices.contains(index + 1) {
            let text = CommandLine.arguments[index + 1]
            let preferences = settings.preferences
            Task { [service] in
                do {
                    let started = ContinuousClock.now
                    let outcome = try await service.translate(text, preferences: preferences)
                    let elapsed = (ContinuousClock.now - started).formatted(.units(allowed: [.milliseconds]))
                    print("[selftest] \(outcome.engine.rawValue) in \(elapsed): \(text) → \(outcome.translation.text)")
                } catch {
                    print("[selftest] failed: \(error)")
                }
                fflush(stdout)
            }
        }
        // `open TransPop.app --args --selftest-translate` translates a fixed word at launch,
        // to check the network path of the app process without a key press.
        if CommandLine.arguments.contains("--selftest-translate") {
            Task { [translator] in
                for word in ["branch", "build"] {
                    do {
                        let translation = try await translator.translate(word, from: "auto", to: "vi")
                        print("[selftest] \(word) → \(translation.text)")
                    } catch {
                        print("[selftest] \(word) failed: \(error)")
                    }
                    fflush(stdout)
                }
            }
        }
        // `--selftest-settings --snapshot <png>` opens Settings and saves a picture of it.
        if CommandLine.arguments.contains("--selftest-settings") {
            openSettings()
            if let pathIndex = CommandLine.arguments.firstIndex(of: "--snapshot"),
               CommandLine.arguments.indices.contains(pathIndex + 1) {
                Task { [settingsWindow] in
                    try? await Task.sleep(for: .milliseconds(800))
                    settingsWindow.writeSnapshot(to: URL(fileURLWithPath: CommandLine.arguments[pathIndex + 1]))
                }
            }
        }
        // `--selftest-popup-permission --snapshot <png>` shows the "Accessibility needed" popup.
        if CommandLine.arguments.contains("--selftest-popup-permission"), let screen = NSScreen.main {
            popup.show(.accessibilityNeeded, anchor: .pointer(CGPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY)))
            if let pathIndex = CommandLine.arguments.firstIndex(of: "--snapshot"),
               CommandLine.arguments.indices.contains(pathIndex + 1) {
                Task { [popup] in
                    try? await Task.sleep(for: .milliseconds(500))
                    popup.writeSnapshot(to: URL(fileURLWithPath: CommandLine.arguments[pathIndex + 1]))
                }
            }
        }
        // `--selftest-popup <word>` shows the popup for a word in the middle of the main screen,
        // with the dictionary expanded, to check the layout without selecting text.
        if let index = CommandLine.arguments.firstIndex(of: "--selftest-popup"),
           CommandLine.arguments.indices.contains(index + 1) {
            let word = CommandLine.arguments[index + 1]
            Task { [translator, popup] in
                guard let screen = NSScreen.main,
                      let translation = try? await translator.translate(word, from: "auto", to: "vi") else { return }
                let center = CGPoint(x: screen.visibleFrame.midX - 200, y: screen.visibleFrame.midY + 200)
                popup.show(.result(translation), anchor: .pointer(center))
                if CommandLine.arguments.contains("--expanded") { popup.toggleDictionary() }
                if let pathIndex = CommandLine.arguments.firstIndex(of: "--snapshot"),
                   CommandLine.arguments.indices.contains(pathIndex + 1) {
                    try? await Task.sleep(for: .milliseconds(500))
                    popup.writeSnapshot(to: URL(fileURLWithPath: CommandLine.arguments[pathIndex + 1]))
                }
            }
        }
        #endif
    }

    func applicationWillTerminate(_ notification: Notification) {
        HotKeyCenter.shared.unregister()
    }

    // MARK: - Settings

    /// Opening Settings re-checks Apple's language packs (they may have changed since the last check);
    /// nothing is checked at launch.
    private func openSettings() {
        apple.invalidateAvailability()
        settingsWindow.show(SettingsView(
            settings: settings,
            apple: apple,
            onShortcutChange: { [weak self] shortcut in self?.changeShortcut(to: shortcut) },
            onShortcutRecording: { [weak self] recording in self?.pauseHotKey(recording) }
        ))
    }

    /// Registers `shortcut`; on failure keeps the current one. Returns an error message for Settings.
    private func changeShortcut(to shortcut: Shortcut) -> String? {
        let previous = settings.shortcut
        do {
            try registerHotKey(shortcut)
        } catch {
            try? registerHotKey(previous)
            return error.localizedDescription
        }
        shortcutStore.save(shortcut)
        shortcutStore.registrationNote = nil
        settings.shortcut = shortcut
        return nil
    }

    /// While the recorder listens, the current hotkey must not fire.
    private func pauseHotKey(_ paused: Bool) {
        if paused {
            HotKeyCenter.shared.unregister()
        } else {
            try? registerHotKey(settings.shortcut)
        }
    }

    // MARK: - Hotkey

    private func registerHotKey(_ shortcut: Shortcut) throws {
        try HotKeyCenter.shared.register(shortcut) { [weak self] in
            self?.translateSelection(source: "hotkey")
        }
        statusMenu?.updateShortcut(shortcut)
    }

    /// Registers the saved shortcut at launch. If the default ⌥D is rejected by the system,
    /// falls back to ⌃⌥D and remembers why, so Settings can show the reason later.
    private func registerHotKey() {
        let shortcut = settings.shortcut
        do {
            try registerHotKey(shortcut)
            shortcutStore.registrationNote = nil
            logger.notice("Registered hotkey \(shortcut.displayString, privacy: .public)")
        } catch {
            logger.error("Failed to register \(shortcut.displayString, privacy: .public): \(error.localizedDescription, privacy: .public)")
            guard shortcut == .default else { return }
            do {
                try registerHotKey(.fallback)
                settings.shortcut = .fallback
                shortcutStore.registrationNote = "\(Shortcut.default.displayString) could not be registered on this macOS version, so \(Shortcut.fallback.displayString) is used instead."

                logger.notice("Registered fallback hotkey \(Shortcut.fallback.displayString, privacy: .public)")
            } catch {
                logger.error("Failed to register fallback hotkey: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: - Translation

    /// Entry point for a translation request: grab the selection, show the popup, translate.
    private func translateSelection(source: String) {
        logger.notice("Translate selection triggered from \(source, privacy: .public)")
        // With a word's popup open, the hotkey toggles its dictionary view. Selecting new text
        // means clicking elsewhere, which closes the popup first.
        if source == "hotkey", popup.canToggleDictionary {
            popup.toggleDictionary()
            return
        }
        currentTask?.cancel()
        // Close first: the popup is a key window, and a synthesized ⌘C must reach the user's app, not the popup.
        popup.close()
        let pointer = NSEvent.mouseLocation

        let preferences = settings.preferences
        currentTask = Task { [textGrabber, service, popup] in
            let clock = ContinuousClock()
            let started = clock.now
            var lines: [String] = []
            var anchor = PopupAnchor.pointer(pointer)
            defer {
                if !lines.isEmpty {
                    print(lines.map { "[\(source)] \($0)" }.joined(separator: "\n"))
                    fflush(stdout)
                }
            }
            do {
                let result = try await textGrabber.grab()
                try Task.checkCancellation()
                let grabbed = clock.now
                let via = "\(result.appName) · \(result.method.rawValue)"
                guard let raw = result.text, let text = TextPreprocessor.prepare(raw) else {
                    lines.append("\(via) · no text selected")
                    popup.show(.message("Chưa có text nào được chọn."), anchor: .pointer(pointer))
                    return
                }
                lines.append("\(via) · \(text.count) chars: \(text)")
                lines.append("  anchor: \(result.selectionBounds.map { "selection \($0)" } ?? "pointer")")
                anchor = result.selectionBounds.map { .selection($0, pointer: pointer) } ?? .pointer(pointer)
                popup.show(.loading, anchor: anchor)

                let outcome = try await service.translate(text, preferences: preferences)
                try Task.checkCancellation()
                let translation = outcome.translation
                popup.update(.result(translation))
                let engine = outcome.engine.rawValue + (outcome.usedFallback ? " (fallback)" : "")
                lines.append("→ \(engine) [\(translation.detectedSource ?? "?")] \(translation.text)\(translation.word == nil ? "" : " + dictionary")")
                lines.append("  grab \(Self.ms(grabbed - started)), translate \(Self.ms(clock.now - grabbed))")
            } catch is CancellationError {
                // A newer request replaced this one.
                lines.removeAll()
            } catch {
                lines.append("Failed: \(error.localizedDescription)")
                let state: PopupState = (error as? TextGrabError) == .accessibilityNotGranted
                    ? .accessibilityNeeded
                    : .message(error.localizedDescription)
                if popup.isVisible {
                    popup.update(state)
                } else {
                    popup.show(state, anchor: anchor)
                }
            }
        }
    }

    private static func ms(_ duration: Duration) -> String {
        duration.formatted(.units(allowed: [.milliseconds]))
    }
}
