// Composes docs/images/dictionary-scene.png for the README: a document window with the word
// "take" selected and the TransPop popup (a snapshot rendered by the app) right under it.
//
// Usage: swift scripts/compose-readme-scene.swift <popup.png> <output.png>
// The popup snapshot comes from a debug build:
//   TransPop --selftest-popup take --expanded --snapshot <popup.png>
import AppKit

let arguments = CommandLine.arguments
guard arguments.count == 3, let popup = NSImage(contentsOfFile: arguments[1]),
      let popupRep = popup.representations.first else {
    print("usage: swift compose-readme-scene.swift <popup.png> <output.png>")
    exit(1)
}

let scale: CGFloat = 2                                   // the popup snapshot is @2x
let popupSize = CGSize(width: CGFloat(popupRep.pixelsWide) / scale, height: CGFloat(popupRep.pixelsHigh) / scale)

// Scene geometry in points (top-left origin; converted when drawing).
let canvas = CGSize(width: 860, height: 150 + popupSize.height + 60)
let window = CGRect(x: 40, y: 40, width: 780, height: canvas.height - 80)
let titleBar: CGFloat = 36
let textOrigin = CGPoint(x: window.minX + 40, y: window.minY + titleBar + 34)
let textWidth = window.width - 80

let body = "Before you leave the station, take the second exit and follow the signs to the old harbour. The walk is short, and the view from the bridge is worth a stop."
let selectedWord = "take"

let image = NSImage(size: canvas, flipped: true) { _ in
    // Backdrop.
    NSColor(calibratedRed: 0.86, green: 0.89, blue: 0.92, alpha: 1).setFill()
    NSBezierPath(rect: CGRect(origin: .zero, size: canvas)).fill()

    // Document window.
    NSGraphicsContext.saveGraphicsState()
    let windowShadow = NSShadow()
    windowShadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
    windowShadow.shadowBlurRadius = 24
    windowShadow.shadowOffset = CGSize(width: 0, height: -10)
    windowShadow.set()
    NSColor.white.setFill()
    NSBezierPath(roundedRect: window, xRadius: 11, yRadius: 11).fill()
    NSGraphicsContext.restoreGraphicsState()
    NSColor.black.withAlphaComponent(0.18).setStroke()
    let outline = NSBezierPath(roundedRect: window, xRadius: 11, yRadius: 11)
    outline.lineWidth = 0.5
    outline.stroke()

    // Title bar.
    NSColor(calibratedWhite: 0.965, alpha: 1).setFill()
    let bar = NSBezierPath(roundedRect: CGRect(x: window.minX, y: window.minY, width: window.width, height: titleBar + 11), xRadius: 11, yRadius: 11)
    bar.fill()
    NSColor(calibratedWhite: 0.965, alpha: 1).setFill()
    NSBezierPath(rect: CGRect(x: window.minX, y: window.minY + titleBar - 1, width: window.width, height: 12)).fill()
    NSColor.white.setFill()
    NSBezierPath(rect: CGRect(x: window.minX, y: window.minY + titleBar, width: window.width, height: 12)).fill()
    NSColor.black.withAlphaComponent(0.1).setFill()
    NSBezierPath(rect: CGRect(x: window.minX, y: window.minY + titleBar, width: window.width, height: 0.5)).fill()
    for (index, color) in [NSColor(calibratedRed: 1, green: 0.37, blue: 0.34, alpha: 1),
                           NSColor(calibratedRed: 1, green: 0.74, blue: 0.18, alpha: 1),
                           NSColor(calibratedRed: 0.16, green: 0.78, blue: 0.25, alpha: 1)].enumerated() {
        color.setFill()
        NSBezierPath(ovalIn: CGRect(x: window.minX + 14 + CGFloat(index) * 20, y: window.minY + 12, width: 12, height: 12)).fill()
    }
    let title = NSAttributedString(string: "Directions.txt", attributes: [
        .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
        .foregroundColor: NSColor(calibratedWhite: 0.3, alpha: 1),
    ])
    title.draw(at: CGPoint(x: window.midX - title.size().width / 2, y: window.minY + 10))

    // Body text, laid out so the selected word's rectangle is known.
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineSpacing = 6
    let text = NSTextStorage(string: body, attributes: [
        .font: NSFont.systemFont(ofSize: 17),
        .foregroundColor: NSColor(calibratedWhite: 0.16, alpha: 1),
        .paragraphStyle: paragraph,
    ])
    let layout = NSLayoutManager()
    let container = NSTextContainer(size: CGSize(width: textWidth, height: .greatestFiniteMagnitude))
    container.lineFragmentPadding = 0
    layout.addTextContainer(container)
    text.addLayoutManager(layout)
    let wordRange = (body as NSString).range(of: selectedWord)
    let glyphs = layout.glyphRange(forCharacterRange: wordRange, actualCharacterRange: nil)
    var wordRect = layout.boundingRect(forGlyphRange: glyphs, in: container)
    wordRect.origin.x += textOrigin.x
    wordRect.origin.y += textOrigin.y
    let lineHeight = NSFont.systemFont(ofSize: 17).ascender - NSFont.systemFont(ofSize: 17).descender
    let highlight = CGRect(x: wordRect.minX - 1, y: wordRect.minY, width: wordRect.width + 2, height: lineHeight + 2)

    NSColor(calibratedRed: 0.70, green: 0.84, blue: 1, alpha: 1).setFill()
    NSBezierPath(roundedRect: highlight, xRadius: 2, yRadius: 2).fill()
    layout.drawGlyphs(forGlyphRange: layout.glyphRange(for: container), at: textOrigin)

    // Popup directly under the selection, left-aligned with it (as TransPop places it).
    let popupRect = CGRect(x: highlight.minX, y: highlight.maxY + 6, width: popupSize.width, height: popupSize.height)
    NSGraphicsContext.saveGraphicsState()
    let popupShadow = NSShadow()
    popupShadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
    popupShadow.shadowBlurRadius = 18
    popupShadow.shadowOffset = CGSize(width: 0, height: -8)
    popupShadow.set()
    NSColor.white.setFill()
    NSBezierPath(roundedRect: popupRect.insetBy(dx: 1, dy: 1), xRadius: 10, yRadius: 10).fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: popupRect, xRadius: 10, yRadius: 10).addClip()
    popup.draw(in: popupRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    NSGraphicsContext.restoreGraphicsState()
    return true
}

// Render at @2x.
guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(canvas.width * scale), pixelsHigh: Int(canvas.height * scale),
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { exit(1) }
rep.size = canvas
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
image.draw(in: CGRect(origin: .zero, size: canvas))
NSGraphicsContext.restoreGraphicsState()
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: arguments[2]))
print("wrote \(arguments[2]) (\(rep.pixelsWide)×\(rep.pixelsHigh))")
