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

    /// Entry point for a translation request. For now it grabs and logs the text; translation and the popup come in M3–M4.
    private func translateSelection(source: String) {
        logger.notice("Translate selection triggered from \(source, privacy: .public)")
        currentTask?.cancel()
        currentTask = Task { [textGrabber] in
            let started = ContinuousClock.now
            let output: String
            do {
                let result = try await textGrabber.grab()
                let via = "\(result.appName) · \(result.method.rawValue)"
                if let raw = result.text, let text = TextPreprocessor.prepare(raw) {
                    output = "\(via) · \(text.count) chars: \(text)"
                } else {
                    output = "\(via) · no text selected"
                }
            } catch {
                output = "Grab failed: \(error.localizedDescription)"
            }
            guard !Task.isCancelled else { return }
            let elapsed = ContinuousClock.now - started
            print("[\(source)] \(output) [\(elapsed.formatted(.units(allowed: [.milliseconds])))]")
            fflush(stdout)
        }
    }
}
