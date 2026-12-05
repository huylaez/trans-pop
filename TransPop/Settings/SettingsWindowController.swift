import AppKit
import SwiftUI

/// Owns the single Settings window. TransPop has no Dock icon, so the app is activated
/// when the window opens to bring it in front.
///
/// The window is as tall as the form but never taller than the screen (see `SettingsView`); the
/// height is only known once the form has measured itself, so the window is centered after that
/// first resize and kept fully on screen whenever its height changes.
final class SettingsWindowController {
    private var window: NSWindow?
    private var resizeObserver: NSObjectProtocol?
    private var centersOnNextResize = false

    func show<Content: View>(_ content: Content) {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: content))
            window.title = "TransPop Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
            centersOnNextResize = true
            resizeObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didResizeNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.windowDidResize() }
            }
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private func windowDidResize() {
        guard let window else { return }
        if centersOnNextResize {
            centersOnNextResize = false
            window.center()
        }
        guard let visible = (window.screen ?? NSScreen.main)?.visibleFrame else { return }
        var origin = window.frame.origin
        origin.y = min(max(origin.y, visible.minY), visible.maxY - window.frame.height)
        if origin != window.frame.origin {
            window.setFrameOrigin(origin)
        }
    }

    #if DEBUG
    /// Writes the whole form to a PNG, also the part scrolled out of view (layout check without
    /// screen recording permission).
    func writeSnapshot(to url: URL) {
        guard let content = window?.contentView else { return }
        let view = Self.firstScrollView(in: content)?.documentView ?? content
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }

    private static func firstScrollView(in view: NSView) -> NSScrollView? {
        if let scrollView = view as? NSScrollView { return scrollView }
        for subview in view.subviews {
            if let found = firstScrollView(in: subview) { return found }
        }
        return nil
    }
    #endif
}
