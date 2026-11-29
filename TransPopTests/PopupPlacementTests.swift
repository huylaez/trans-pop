import CoreGraphics
import Testing
@testable import TransPop

struct PopupPlacementTests {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 875)
    private let size = CGSize(width: 300, height: 80)

    @Test func defaultsToBelowRightOfThePointer() {
        let frame = PopupPlacement.frame(pointer: CGPoint(x: 500, y: 500), size: size, visibleFrame: screen)
        #expect(frame.minX == 504)
        #expect(frame.maxY == 478)
    }

    @Test func flipsLeftNearTheRightEdge() {
        let frame = PopupPlacement.frame(pointer: CGPoint(x: 1300, y: 500), size: size, visibleFrame: screen)
        #expect(frame.maxX == 1296)
    }

    @Test func flipsAboveNearTheBottomEdge() {
        let frame = PopupPlacement.frame(pointer: CGPoint(x: 500, y: 60), size: size, visibleFrame: screen)
        #expect(frame.minY == 68)
    }

    @Test func staysInsideTheScreenWhenTallerThanTheSpaceAbove() {
        let tall = CGSize(width: 300, height: 400)
        let frame = PopupPlacement.frame(pointer: CGPoint(x: 500, y: 600), size: tall, visibleFrame: screen)
        #expect(screen.contains(frame))
    }

    @Test func sitsDirectlyBelowTheSelection() {
        let selection = CGRect(x: 200, y: 600, width: 180, height: 18)
        let frame = PopupPlacement.frame(anchor: .selection(selection, pointer: CGPoint(x: 380, y: 610)), size: size, visibleFrame: screen)
        #expect(frame.minX == 200)
        #expect(frame.maxY == 594)
    }

    @Test func goesAboveTheSelectionNearTheBottom() {
        let selection = CGRect(x: 200, y: 40, width: 180, height: 18)
        let frame = PopupPlacement.frame(anchor: .selection(selection, pointer: CGPoint(x: 380, y: 50)), size: size, visibleFrame: screen)
        #expect(frame.minY == 64)
    }

    @Test func fallsBackToThePointerForAScreenTallSelection() {
        let selection = CGRect(x: 100, y: 20, width: 600, height: 840)
        let pointer = CGPoint(x: 500, y: 500)
        let frame = PopupPlacement.frame(anchor: .selection(selection, pointer: pointer), size: size, visibleFrame: screen)
        #expect(frame == PopupPlacement.frame(pointer: pointer, size: size, visibleFrame: screen))
    }

    @Test func convertsAccessibilityRectsToAppKitCoordinates() {
        let ax = CGRect(x: 200, y: 100, width: 180, height: 18)
        #expect(PopupPlacement.appKitRect(fromAXRect: ax, primaryScreenHeight: 900) == CGRect(x: 200, y: 782, width: 180, height: 18))
    }

    @Test func worksOnASecondaryScreenWithNegativeOrigin() {
        let left = CGRect(x: -1920, y: 0, width: 1920, height: 1055)
        let frame = PopupPlacement.frame(pointer: CGPoint(x: -100, y: 300), size: size, visibleFrame: left)
        #expect(left.contains(frame))
        #expect(frame.maxX == -104)
    }
}
