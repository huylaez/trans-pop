// Renders tools/share-card.html into assets/share-card.png (1200 × 630 pixels), the image link
// previews show. Uses WebKit, so the page is drawn with the system font.
//
// Usage (from the repository root):
//   swift tools/render-share-card.swift
import AppKit
import WebKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let source = root.appendingPathComponent("tools/share-card.html")
let output = root.appendingPathComponent("assets/share-card.png")
let size = NSSize(width: 1200, height: 630)

final class Renderer: NSObject, WKNavigationDelegate {
    let view = WKWebView(frame: NSRect(origin: .zero, size: size))

    func start() {
        view.navigationDelegate = self
        view.loadFileURL(source, allowingReadAccessTo: root)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Give the logo image a moment to decode before taking the snapshot.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let config = WKSnapshotConfiguration()
            config.rect = NSRect(origin: .zero, size: size)
            webView.takeSnapshot(with: config) { image, error in
                guard let image else { fail("Snapshot failed: \(String(describing: error))") }
                save(image)
                exit(0)
            }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        fail("Load failed: \(error)")
    }
}

/// Draws the snapshot into an exact 1200 × 630 bitmap, whatever the screen's scale.
func save(_ image: NSImage) {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    context.imageInterpolation = .high
    NSGraphicsContext.current = context
    image.draw(in: NSRect(origin: .zero, size: size))
    NSGraphicsContext.restoreGraphicsState()
    do {
        try rep.representation(using: .png, properties: [:])!.write(to: output)
        print("Wrote \(output.path)")
    } catch {
        fail("Can't write \(output.path): \(error)")
    }
}

func fail(_ message: String) -> Never {
    print(message)
    exit(1)
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let renderer = Renderer()
renderer.start()
DispatchQueue.main.asyncAfter(deadline: .now() + 30) { fail("Timed out") }
app.run()
