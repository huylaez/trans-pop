import AppKit
import Testing
@testable import TransPop

struct MenuBarIconTests {
    /// The icon drawn at 2x: one pixel per grid unit (36 × 32), top-left origin.
    private func render() -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 36, pixelsHigh: 32,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = MenuBarIcon.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        MenuBarIcon.make().draw(in: NSRect(origin: .zero, size: MenuBarIcon.size))
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    private func alpha(_ rep: NSBitmapImageRep, _ x: Int, _ y: Int) -> CGFloat {
        rep.colorAt(x: x, y: y)?.alphaComponent ?? 0
    }

    @Test func isASixteenPointTallTemplate() {
        let image = MenuBarIcon.make()
        #expect(image.isTemplate)
        #expect(image.size == NSSize(width: 18, height: 16))
        #expect(image.accessibilityDescription == "TransPop")
    }

    @Test func drawsTheLetterAndASolidPopup() {
        let rep = render()
        #expect(alpha(rep, 17, 3) > 0.5) // top of the A
        #expect(alpha(rep, 6, 28) > 0.9) // popup body, beside 文
        #expect(alpha(rep, 17, 14) > 0.5) // popup pointer, between the A's legs
        #expect(alpha(rep, 13, 14) < 0.2) // clear between the pointer and the A's left leg
    }

    @Test func cutsTheCharacterOutOfThePopup() {
        let rep = render()
        #expect(alpha(rep, 16, 21) < 0.2) // the bar of 文
        #expect(alpha(rep, 20, 21) < 0.2)
    }

    @Test func leavesTheCornersClear() {
        let rep = render()
        #expect(alpha(rep, 1, 1) < 0.05)
        #expect(alpha(rep, 34, 1) < 0.05)
        #expect(alpha(rep, 0, 31) < 0.05) // the popup's rounded corner
    }
}
