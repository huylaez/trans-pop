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
    private var statusMenu: StatusMenuController?
    private let textGrabber: TextGrabber = SelectedTextGrabber()
    private let translator: Translator = GoogleGtxTranslator()
    private var currentTask: Task<Void, Never>?

    private var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The app is the test host; don't grab the hotkey or add a menu bar icon during tests.
        guard !isRunningUnitTests else { return }
        let statusMenu = StatusMenuController(onTranslate: { [weak self] in
            self?.translateSelection(source: "menu")
        })
        self.statusMenu = statusMenu
        registerHotKey()
    }

    func applicationWillTerminate(_ notification: Notification) {
        HotKeyCenter.shared.unregister()
    }

    /// Registers the saved shortcut. If the default ⌥D is rejected by the system,
    /// falls back to ⌃⌥D and remembers why, so Settings can show the reason later.
    private func registerHotKey() {
        let shortcut = shortcutStore.load()
        do {
            try HotKeyCenter.shared.register(shortcut) { [weak self] in
                self?.translateSelection(source: "hotkey")
            }
            statusMenu?.updateShortcut(shortcut)
            shortcutStore.registrationNote = nil
            logger.notice("Registered hotkey \(shortcut.displayString, privacy: .public)")
        } catch {
            logger.error("Failed to register \(shortcut.displayString, privacy: .public): \(error.localizedDescription, privacy: .public)")
            guard shortcut == .default else { return }
            do {
                try HotKeyCenter.shared.register(.fallback) { [weak self] in
                    self?.translateSelection(source: "hotkey")
                }
                shortcutStore.registrationNote = "\(Shortcut.default.displayString) could not be registered on this macOS version, so \(Shortcut.fallback.displayString) is used instead."
                statusMenu?.updateShortcut(.fallback)
                logger.notice("Registered fallback hotkey \(Shortcut.fallback.displayString, privacy: .public)")
            } catch {
                logger.error("Failed to register fallback hotkey: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Entry point for a translation request. Until the popup exists (M4) the result is logged.
    /// Direction is fixed to auto → Vietnamese until Settings (M6).
    private func translateSelection(source: String) {
        logger.notice("Translate selection triggered from \(source, privacy: .public)")
        currentTask?.cancel()
        currentTask = Task { [textGrabber, translator] in
            let clock = ContinuousClock()
            let started = clock.now
            var lines: [String] = []
            do {
                let result = try await textGrabber.grab()
                let grabbed = clock.now
                let via = "\(result.appName) · \(result.method.rawValue)"
                guard let raw = result.text, let text = TextPreprocessor.prepare(raw) else {
                    lines.append("\(via) · no text selected")
                    throw CancellationError()
                }
                lines.append("\(via) · \(text.count) chars: \(text)")

                let translation = try await translator.translate(text, from: "auto", to: "vi")
                lines.append("→ [\(translation.detectedSource ?? "?") → vi] \(translation.text)")
                if let word = translation.word {
                    lines.append("  word: \(word.source) \(word.phonetic.map { "· \($0)" } ?? "") · \(word.alternatives.count) alternatives · \(word.definitions.count) definitions")
                }
                lines.append("  grab \(Self.ms(grabbed - started)), translate \(Self.ms(clock.now - grabbed))")
            } catch is CancellationError {
                // Either nothing was selected (already logged) or a newer request replaced this one.
            } catch {
                lines.append("Failed: \(error.localizedDescription)")
            }
            guard !Task.isCancelled else { return }
            print(lines.map { "[\(source)] \($0)" }.joined(separator: "\n"))
            fflush(stdout)
        }
    }

    private static func ms(_ duration: Duration) -> String {
        duration.formatted(.units(allowed: [.milliseconds]))
    }
}
