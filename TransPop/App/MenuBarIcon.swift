import AppKit

/// The menu bar icon: the app icon's mark in one color. A selected "A" above the popup,
/// with 文 cut out of the popup and a 1 pt gap between them. 16 pt tall, like the system's
/// menu bar icons. Drawn in code as a template image, so it is sharp at every scale and
/// macOS tints it for light, dark and highlighted menu bars.
/// See DESIGN.md → "App icon".
enum MenuBarIcon {
    /// Point size of the icon in the menu bar.
    static let size = NSSize(width: 18, height: 16)

    /// The drawing uses a 36 × 32 grid (2 units per point), top-left origin.
    static func make() -> NSImage {
        let image = NSImage(size: size, flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.scaleBy(x: size.width / 36, y: size.height / 32)
            NSColor.black.set()

            stroke(letterA(), width: 2.0)
            popup().fill()

            // 文 is cut out of the popup, so the menu bar shows through it.
            context.setBlendMode(.clear)
            stroke(wen(), width: 1.9)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "TransPop"
        return image
    }

    // MARK: - Shapes (36 × 32 grid)

    private static func letterA() -> NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 13.5, y: 11.9))
        path.line(to: NSPoint(x: 18, y: 1.2))
        path.line(to: NSPoint(x: 22.5, y: 11.9))
        path.move(to: NSPoint(x: 15.2, y: 8.2))
        path.line(to: NSPoint(x: 20.8, y: 8.2))
        return path
    }

    /// The popup's body and pointer as one outline, so no seam shows between them. The tip is
    /// 2 units (1 pt) below the A's feet (11.9, plus half the 2-unit stroke).
    private static func popup() -> NSBezierPath {
        let left: CGFloat = 5, right: CGFloat = 31, top: CGFloat = 17.3, bottom: CGFloat = 32
        let radius: CGFloat = 5, pointerTip = NSPoint(x: 18, y: 14.9), pointerHalfWidth: CGFloat = 3.6
        let path = NSBezierPath()
        path.move(to: NSPoint(x: left, y: top + radius))
        path.appendArc(from: NSPoint(x: left, y: top), to: NSPoint(x: left + radius, y: top), radius: radius)
        path.line(to: NSPoint(x: pointerTip.x - pointerHalfWidth, y: top))
        path.line(to: pointerTip)
        path.line(to: NSPoint(x: pointerTip.x + pointerHalfWidth, y: top))
        path.appendArc(from: NSPoint(x: right, y: top), to: NSPoint(x: right, y: top + radius), radius: radius)
        path.appendArc(from: NSPoint(x: right, y: bottom), to: NSPoint(x: right - radius, y: bottom), radius: radius)
        path.appendArc(from: NSPoint(x: left, y: bottom), to: NSPoint(x: left, y: bottom - radius), radius: radius)
        path.close()
        return path
    }

    /// 文, the same drawing as in `scripts/app-icon.svg` (1024 grid), scaled into the popup
    /// and centered in its body.
    private static func wen() -> NSBezierPath {
        let scale: CGFloat = 9.6 / 174
        func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
            NSPoint(x: 18 + (x - 512) * scale, y: 24.65 + (y - 690) * scale)
        }
        let path = NSBezierPath()
        path.move(to: p(506, 603))
        path.line(to: p(522, 638))
        path.move(to: p(420, 638))
        path.line(to: p(604, 638))
        path.move(to: p(570, 638))
        path.curve(to: p(422, 776), controlPoint1: p(546, 724), controlPoint2: p(492, 756))
        path.move(to: p(456, 638))
        path.curve(to: p(604, 772), controlPoint1: p(498, 724), controlPoint2: p(548, 756))
        return path
    }

    private static func stroke(_ path: NSBezierPath, width: CGFloat) {
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }
}
