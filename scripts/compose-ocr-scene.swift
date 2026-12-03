// Composes docs/images/ocr-scene.png for the README: a paused video with a burned-in subtitle,
// the area dragged around it with ⌥⇧D, and the TransPop popup (a snapshot rendered by the app)
// right under the area.
//
// Usage:
//   swift scripts/compose-ocr-scene.swift --area <area.png>         writes just the dragged area, to OCR it
//   swift scripts/compose-ocr-scene.swift <popup.png> <output.png> [--dark]
//                                                                   writes the scene with the popup,
//                                                                   in dark mode with --dark
// The text comes from the app's real path, in a debug build:
//   TransPop --selftest-ocr <area.png>                     prints the recognized text and its translation
//   TransPop --selftest-popup "<recognized text>" [--dark] --snapshot <popup.png>
import AppKit

let dark = CommandLine.arguments.contains("--dark")
let arguments = CommandLine.arguments.filter { $0 != "--dark" }
let scale: CGFloat = 2

let subtitle = "Take the second exit and follow the signs to the old harbour."
let subtitleFont = NSFont.systemFont(ofSize: 21, weight: .semibold)

// Scene geometry in points (top-left origin).
let window = CGRect(x: 40, y: 40, width: 780, height: 330)
let titleBar: CGFloat = 32
let frame = CGRect(x: window.minX, y: window.minY + titleBar, width: window.width, height: window.height - titleBar)

func subtitleRect() -> CGRect {
    let size = NSAttributedString(string: subtitle, attributes: [.font: subtitleFont]).size()
    return CGRect(x: frame.midX - size.width / 2, y: frame.maxY - 64, width: ceil(size.width), height: ceil(size.height))
}

/// The area the user dragged: the subtitle with some room around it.
let area = subtitleRect().insetBy(dx: -14, dy: -10)

func drawVideo() {
    // Window with a dark title bar.
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowBlurRadius = 24
    shadow.shadowOffset = CGSize(width: 0, height: -10)
    shadow.set()
    NSColor(calibratedWhite: 0.11, alpha: 1).setFill()
    NSBezierPath(roundedRect: window, xRadius: 11, yRadius: 11).fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: window, xRadius: 11, yRadius: 11).addClip()

    // Video frame: dusk sky, water, a pier and a lighthouse, all drawn as shapes.
    NSGradient(colors: [
        NSColor(calibratedRed: 0.22, green: 0.29, blue: 0.47, alpha: 1),
        NSColor(calibratedRed: 0.86, green: 0.55, blue: 0.42, alpha: 1),
        NSColor(calibratedRed: 0.97, green: 0.78, blue: 0.55, alpha: 1),
    ])!.draw(in: CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height * 0.62), angle: 90)
    // Setting sun, cut off by the horizon (the water is drawn over it).
    NSColor(calibratedRed: 1, green: 0.88, blue: 0.66, alpha: 0.95).setFill()
    NSBezierPath(ovalIn: CGRect(x: frame.minX + 470, y: frame.minY + frame.height * 0.62 - 40, width: 70, height: 70)).fill()
    NSGradient(colors: [
        NSColor(calibratedRed: 0.16, green: 0.24, blue: 0.34, alpha: 1),
        NSColor(calibratedRed: 0.07, green: 0.11, blue: 0.17, alpha: 1),
    ])!.draw(in: CGRect(x: frame.minX, y: frame.minY + frame.height * 0.62, width: frame.width, height: frame.height * 0.38), angle: 90)
    // The sun's reflection.
    NSColor(calibratedRed: 1, green: 0.85, blue: 0.6, alpha: 0.35).setFill()
    for index in 0..<5 {
        let width = CGFloat(60 - index * 9)
        NSBezierPath(rect: CGRect(x: frame.minX + 505 - width / 2, y: frame.minY + frame.height * 0.62 + 8 + CGFloat(index) * 12, width: width, height: 3)).fill()
    }
    // Far shore.
    NSColor(calibratedRed: 0.2, green: 0.22, blue: 0.33, alpha: 1).setFill()
    let shore = NSBezierPath()
    shore.move(to: CGPoint(x: frame.minX, y: frame.minY + frame.height * 0.62))
    shore.line(to: CGPoint(x: frame.minX, y: frame.minY + frame.height * 0.55))
    shore.curve(to: CGPoint(x: frame.minX + 300, y: frame.minY + frame.height * 0.585),
                controlPoint1: CGPoint(x: frame.minX + 90, y: frame.minY + frame.height * 0.52),
                controlPoint2: CGPoint(x: frame.minX + 200, y: frame.minY + frame.height * 0.6))
    shore.line(to: CGPoint(x: frame.minX + 300, y: frame.minY + frame.height * 0.62))
    shore.close()
    shore.fill()
    // Lighthouse.
    let base = CGPoint(x: frame.minX + 150, y: frame.minY + frame.height * 0.575)
    NSColor(calibratedWhite: 0.93, alpha: 1).setFill()
    let tower = NSBezierPath()
    tower.move(to: CGPoint(x: base.x - 11, y: base.y))
    tower.line(to: CGPoint(x: base.x - 7, y: base.y - 72))
    tower.line(to: CGPoint(x: base.x + 7, y: base.y - 72))
    tower.line(to: CGPoint(x: base.x + 11, y: base.y))
    tower.close()
    tower.fill()
    NSColor(calibratedRed: 0.8, green: 0.25, blue: 0.22, alpha: 1).setFill()
    NSBezierPath(rect: CGRect(x: base.x - 9.5, y: base.y - 46, width: 19, height: 10)).fill()
    NSBezierPath(rect: CGRect(x: base.x - 8.3, y: base.y - 24, width: 16.6, height: 10)).fill()
    NSColor(calibratedRed: 1, green: 0.92, blue: 0.6, alpha: 1).setFill()
    NSBezierPath(rect: CGRect(x: base.x - 6, y: base.y - 82, width: 12, height: 10)).fill()
    // Pier.
    NSColor(calibratedRed: 0.09, green: 0.1, blue: 0.13, alpha: 1).setFill()
    NSBezierPath(rect: CGRect(x: frame.minX + 560, y: frame.minY + frame.height * 0.66, width: 220, height: 7)).fill()
    for index in 0..<6 {
        NSBezierPath(rect: CGRect(x: frame.minX + 575 + CGFloat(index) * 38, y: frame.minY + frame.height * 0.66, width: 4, height: 22)).fill()
    }

    // Burned-in subtitle: part of the picture, so it can't be selected.
    let shadowText = NSShadow()
    shadowText.shadowColor = NSColor.black.withAlphaComponent(0.85)
    shadowText.shadowBlurRadius = 3
    shadowText.shadowOffset = CGSize(width: 0, height: -1)
    NSAttributedString(string: subtitle, attributes: [
        .font: subtitleFont,
        .foregroundColor: NSColor.white,
        .shadow: shadowText,
    ]).draw(at: subtitleRect().origin)

    // Player controls.
    NSColor.white.withAlphaComponent(0.25).setFill()
    NSBezierPath(roundedRect: CGRect(x: frame.minX + 20, y: frame.maxY - 22, width: frame.width - 40, height: 4), xRadius: 2, yRadius: 2).fill()
    NSColor.white.setFill()
    NSBezierPath(roundedRect: CGRect(x: frame.minX + 20, y: frame.maxY - 22, width: (frame.width - 40) * 0.42, height: 4), xRadius: 2, yRadius: 2).fill()

    // Title bar.
    NSColor(calibratedWhite: 0.15, alpha: 1).setFill()
    NSBezierPath(rect: CGRect(x: window.minX, y: window.minY, width: window.width, height: titleBar)).fill()
    for (index, color) in [NSColor(calibratedRed: 1, green: 0.37, blue: 0.34, alpha: 1),
                           NSColor(calibratedRed: 1, green: 0.74, blue: 0.18, alpha: 1),
                           NSColor(calibratedRed: 0.16, green: 0.78, blue: 0.25, alpha: 1)].enumerated() {
        color.setFill()
        NSBezierPath(ovalIn: CGRect(x: window.minX + 14 + CGFloat(index) * 20, y: window.minY + 10, width: 12, height: 12)).fill()
    }
    let title = NSAttributedString(string: "Harbour walk.mp4", attributes: [
        .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
        .foregroundColor: NSColor(calibratedWhite: 0.78, alpha: 1),
    ])
    title.draw(at: CGPoint(x: window.midX - title.size().width / 2, y: window.minY + 8))
    NSGraphicsContext.restoreGraphicsState()
}

func render(size: CGSize, origin: CGPoint = .zero, to path: String, draw: @escaping () -> Void) throws {
    let image = NSImage(size: size, flipped: true) { _ in
        let transform = NSAffineTransform()
        transform.translateX(by: -origin.x, yBy: -origin.y)
        transform.concat()
        draw()
        return true
    }
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { exit(1) }
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: CGRect(origin: .zero, size: size))
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    print("wrote \(path) (\(rep.pixelsWide)×\(rep.pixelsHigh))")
}

if arguments.count == 3, arguments[1] == "--area" {
    // Just the dragged area, as ScreenCaptureKit would capture it.
    try render(size: area.size, origin: area.origin, to: arguments[2]) { drawVideo() }
    exit(0)
}

guard arguments.count == 3, let popup = NSImage(contentsOfFile: arguments[1]), let popupRep = popup.representations.first else {
    print("usage: swift compose-ocr-scene.swift --area <area.png> | <popup.png> <output.png> [--dark]")
    exit(1)
}
let popupSize = CGSize(width: CGFloat(popupRep.pixelsWide) / scale, height: CGFloat(popupRep.pixelsHigh) / scale)
// Directly under the area, left-aligned with it (as TransPop places it).
let popupRect = CGRect(x: area.minX, y: area.maxY + 6, width: popupSize.width, height: popupSize.height)
let canvas = CGSize(width: 860, height: max(window.maxY, popupRect.maxY) + 40)

try render(size: canvas, to: arguments[2]) {
    (dark ? NSColor(calibratedRed: 0.11, green: 0.12, blue: 0.14, alpha: 1)
          : NSColor(calibratedRed: 0.86, green: 0.89, blue: 0.92, alpha: 1)).setFill()
    NSBezierPath(rect: CGRect(origin: .zero, size: canvas)).fill()
    drawVideo()

    // The dragged area: undimmed, white border, the rest of the screen slightly dimmed.
    let dim = NSBezierPath(rect: CGRect(origin: .zero, size: canvas))
    dim.append(NSBezierPath(rect: area))
    dim.windingRule = .evenOdd
    NSColor.black.withAlphaComponent(0.22).setFill()
    dim.fill()
    NSColor.white.withAlphaComponent(0.95).setStroke()
    let border = NSBezierPath(rect: area.insetBy(dx: 0.5, dy: 0.5))
    border.lineWidth = 1
    border.stroke()

    // Popup.
    NSGraphicsContext.saveGraphicsState()
    let popupShadow = NSShadow()
    popupShadow.shadowColor = NSColor.black.withAlphaComponent(dark ? 0.55 : 0.3)
    popupShadow.shadowBlurRadius = 18
    popupShadow.shadowOffset = CGSize(width: 0, height: -8)
    popupShadow.set()
    (dark ? NSColor(calibratedWhite: 0.16, alpha: 1) : NSColor.white).setFill()
    NSBezierPath(roundedRect: popupRect.insetBy(dx: 1, dy: 1), xRadius: 10, yRadius: 10).fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: popupRect, xRadius: 10, yRadius: 10).addClip()
    popup.draw(in: popupRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    NSGraphicsContext.restoreGraphicsState()
}
