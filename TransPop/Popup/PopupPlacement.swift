import CoreGraphics

/// What the popup is placed next to.
nonisolated enum PopupAnchor: Equatable {
    /// The pointer location.
    case pointer(CGPoint)
    /// The selection's bounds; `pointer` is the fallback when there is no room around the selection.
    case selection(CGRect, pointer: CGPoint)

    /// The point used to pick the screen.
    var referencePoint: CGPoint {
        switch self {
        case .pointer(let point): point
        case .selection(let rect, _): CGPoint(x: rect.midX, y: rect.midY)
        }
    }
}

/// Where the popup goes. Pure geometry so it can be unit-tested.
///
/// Coordinates are AppKit screen coordinates (origin bottom-left, y grows upward).
nonisolated enum PopupPlacement {
    /// Horizontal gap between the pointer's hot spot and the popup.
    static let horizontalOffset: CGFloat = 4
    /// Vertical gap below the hot spot; leaves room for the arrow pointer itself.
    static let verticalOffset: CGFloat = 22
    /// Gap when the popup flips above the pointer.
    static let aboveOffset: CGFloat = 8
    /// Gap between the selection and the popup.
    static let selectionGap: CGFloat = 6

    static func frame(anchor: PopupAnchor, size: CGSize, visibleFrame: CGRect) -> CGRect {
        switch anchor {
        case .pointer(let point):
            return frame(pointer: point, size: size, visibleFrame: visibleFrame)
        case .selection(let rect, let pointer):
            return frame(selection: rect, size: size, visibleFrame: visibleFrame)
                ?? frame(pointer: pointer, size: size, visibleFrame: visibleFrame)
        }
    }

    /// Below-right of the pointer by default, flipped left / above when it would leave the screen,
    /// and always clamped inside `visibleFrame`.
    static func frame(pointer: CGPoint, size: CGSize, visibleFrame: CGRect) -> CGRect {
        var x = pointer.x + horizontalOffset
        if x + size.width > visibleFrame.maxX {
            x = pointer.x - horizontalOffset - size.width
        }

        var y = pointer.y - verticalOffset - size.height
        if y < visibleFrame.minY {
            y = pointer.y + aboveOffset
        }
        return clamp(CGRect(origin: CGPoint(x: x, y: y), size: size), to: visibleFrame)
    }

    /// Directly below the selection, left-aligned with it; above it when there is no room below.
    /// Returns nil when neither fits, so the caller can fall back to the pointer.
    static func frame(selection: CGRect, size: CGSize, visibleFrame: CGRect) -> CGRect? {
        let below = selection.minY - selectionGap - size.height
        let above = selection.maxY + selectionGap
        let y: CGFloat
        if below >= visibleFrame.minY {
            y = below
        } else if above + size.height <= visibleFrame.maxY {
            y = above
        } else {
            return nil
        }
        return clamp(CGRect(origin: CGPoint(x: selection.minX, y: y), size: size), to: visibleFrame)
    }

    /// Accessibility rects use a top-left origin on the primary display with y growing downward.
    static func appKitRect(fromAXRect rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryScreenHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    private static func clamp(_ frame: CGRect, to visibleFrame: CGRect) -> CGRect {
        var frame = frame
        frame.origin.x = min(max(frame.minX, visibleFrame.minX), visibleFrame.maxX - frame.width)
        frame.origin.y = min(max(frame.minY, visibleFrame.minY), visibleFrame.maxY - frame.height)
        return frame
    }
}
