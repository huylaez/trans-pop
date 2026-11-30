import AppKit
import SwiftUI

/// Owns the single Settings window. TransPop has no Dock icon, so the app is activated
/// when the window opens to bring it in front.
final class SettingsWindowController {
    private var window: NSWindow?

    func show<Content: View>(_ content: Content) {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: content))
            window.title = "TransPop Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    #if DEBUG
    /// Writes the window content to a PNG (layout check without screen recording permission).
    func writeSnapshot(to url: URL) {
        guard let view = window?.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
    #endif
}
