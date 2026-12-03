// Composes a README scene: a document window with some text selected and the TransPop popup (a
// snapshot rendered by the app) right under the selection, as TransPop places it.
//
// Usage: swift scripts/compose-readme-scene.swift <popup.png> <output.png>
//            [--title <window title>] [--text <body, \n for line breaks>] [--select <text to select>]
//            [--width <window width in points>] [--compact]
// --compact leaves out the title bar and tightens the margins, so the scene is just the text and
// the popup (used for the grammar and polish images).
// Without options it draws docs/images/dictionary-scene.png's scene (the word "take" selected).
// The popup snapshots come from a debug build:
//   TransPop --selftest-popup take --expanded --snapshot <popup.png>              (dictionary)
//   TransPop --selftest-popup-grammar fix --replace --snapshot <popup.png>        (fix grammar)
//   TransPop --selftest-popup-grammar polish --replace --snapshot <popup.png>     (polish)
import AppKit

var arguments = Array(CommandLine.arguments.dropFirst())
func option(_ name: String) -> String? {
    guard let index = arguments.firstIndex(of: name), arguments.indices.contains(index + 1) else { return nil }
    let value = arguments[index + 1]
    arguments.removeSubrange(index...(index + 1))
    return value
}
let windowTitle = option("--title") ?? "Directions.txt"
let body = (option("--text") ?? "Before you leave the station, take the second exit and follow the signs to the old harbour. The walk is short, and the view from the bridge is worth a stop.")
    .replacingOccurrences(of: "\\n", with: "\n")
let selected = option("--select") ?? "take"
let windowWidth = option("--width").flatMap { Double($0) }.map { CGFloat($0) } ?? 780
let compact = arguments.contains("--compact")
arguments.removeAll { $0 == "--compact" }

guard arguments.count == 2, let popup = NSImage(contentsOfFile: arguments[0]),
      let popupRep = popup.representations.first else {
    print("usage: swift compose-readme-scene.swift <popup.png> <output.png> [--title T] [--text BODY] [--select TEXT] [--width W]")
    exit(1)
}
let outputPath = arguments[1]

let scale: CGFloat = 2                                   // the popup snapshot is @2x
let popupSize = CGSize(width: CGFloat(popupRep.pixelsWide) / scale, height: CGFloat(popupRep.pixelsHigh) / scale)

// Text layout first: the window's height depends on it.
let fontSize: CGFloat = 17
let paragraph = NSMutableParagraphStyle()
paragraph.lineSpacing = 6
let text = NSTextStorage(string: body, attributes: [
    .font: NSFont.systemFont(ofSize: fontSize),
    .foregroundColor: NSColor(calibratedWhite: 0.16, alpha: 1),
    .paragraphStyle: paragraph,
])
let layout = NSLayoutManager()
// Margins in points: outside the window (room for its shadow), around the text, below the popup.
let outerMargin: CGFloat = compact ? 24 : 40
let sidePadding: CGFloat = compact ? 22 : 40
let topPadding: CGFloat = compact ? 20 : 34
let bottomPadding: CGFloat = compact ? 22 : 40
let container = NSTextContainer(size: CGSize(width: windowWidth - 2 * sidePadding, height: .greatestFiniteMagnitude))
container.lineFragmentPadding = 0
layout.addTextContainer(container)
text.addLayoutManager(layout)
layout.ensureLayout(for: container)
let textHeight = layout.usedRect(for: container).height

let selectedRange = (body as NSString).range(of: selected)
guard selectedRange.location != NSNotFound else {
    print("error: \"\(selected)\" isn't in the text")
    exit(1)
}
let selectedGlyphs = layout.glyphRange(forCharacterRange: selectedRange, actualCharacterRange: nil)
let lineHeight = NSFont.systemFont(ofSize: fontSize).ascender - NSFont.systemFont(ofSize: fontSize).descender
// One rectangle per line of the selection, in text coordinates.
var selectionRects: [CGRect] = []
layout.enumerateLineFragments(forGlyphRange: selectedGlyphs) { _, usedRect, _, lineGlyphs, _ in
    let part = NSIntersectionRange(lineGlyphs, selectedGlyphs)
    guard part.length > 0 else { return }
    // Leave out a trailing space or line break at the end of the line.
    var trimmed = part
    let characters = layout.characterRange(forGlyphRange: part, actualGlyphRange: nil)
    let lineText = (body as NSString).substring(with: characters)
    let trailing = lineText.count - lineText.trimmingCharacters(in: .whitespacesAndNewlines).count
    if trailing > 0, trimmed.length > trailing { trimmed.length -= trailing }
    let rect = layout.boundingRect(forGlyphRange: trimmed, in: container)
    selectionRects.append(CGRect(x: rect.minX - 1, y: usedRect.minY, width: rect.width + 2, height: lineHeight + 2))
}
let selectionBounds = selectionRects.reduce(selectionRects[0]) { $0.union($1) }

// Scene geometry in points (top-left origin; converted when drawing).
let titleBar: CGFloat = compact ? 0 : 36
let window = CGRect(x: outerMargin, y: outerMargin, width: windowWidth,
                    height: titleBar + topPadding + max(textHeight, selectionBounds.maxY) + 6 + popupSize.height + bottomPadding)
let canvas = CGSize(width: window.maxX + outerMargin, height: window.maxY + outerMargin)
let textOrigin = CGPoint(x: window.minX + sidePadding, y: window.minY + titleBar + topPadding)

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
    if !compact {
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
    let title = NSAttributedString(string: windowTitle, attributes: [
        .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
        .foregroundColor: NSColor(calibratedWhite: 0.3, alpha: 1),
    ])
    title.draw(at: CGPoint(x: window.midX - title.size().width / 2, y: window.minY + 10))
    }

    // Selection highlight, one rectangle per line, then the text.
    NSColor(calibratedRed: 0.70, green: 0.84, blue: 1, alpha: 1).setFill()
    for rect in selectionRects {
        NSBezierPath(roundedRect: rect.offsetBy(dx: textOrigin.x, dy: textOrigin.y), xRadius: 2, yRadius: 2).fill()
    }
    layout.drawGlyphs(forGlyphRange: layout.glyphRange(for: container), at: textOrigin)

    // Popup directly under the selection, left-aligned with it (as TransPop places it).
    let bounds = selectionBounds.offsetBy(dx: textOrigin.x, dy: textOrigin.y)
    let popupRect = CGRect(x: bounds.minX, y: bounds.maxY + 6, width: popupSize.width, height: popupSize.height)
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
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: outputPath))
print("wrote \(outputPath) (\(rep.pixelsWide)×\(rep.pixelsHigh))")
