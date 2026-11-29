import AppKit

/// What the popup shows.
enum PopupState: Equatable {
    case loading
    case result(String)
    case message(String)

    var text: String {
        switch self {
        case .loading: "Đang dịch…"
        case .result(let text), .message(let text): text
        }
    }

    /// Loading and messages use the secondary text color; results use the primary one.
    var isSecondary: Bool {
        if case .result = self { return false }
        return true
    }
}

/// Material background with rounded corners and a hairline border, holding a selectable,
/// non-editable text view that scrolls once the text is taller than the allowed height.
final class PopupContentView: NSView {
    static let maxWidth: CGFloat = 320
    static let padding = NSEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)
    static let cornerRadius: CGFloat = 10
    static let fontSize: CGFloat = 14

    let textView: NSTextView
    private let scrollView = NSScrollView()
    private let background = NSVisualEffectView()

    override init(frame frameRect: NSRect) {
        textView = NSTextView(frame: .zero)
        super.init(frame: frameRect)
        configureBackground()
        configureTextView()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Applies `state` and returns the size the popup needs, capped at `maxHeight`.
    func apply(_ state: PopupState, maxHeight: CGFloat) -> CGSize {
        let color: NSColor = state.isSecondary ? .secondaryLabelColor : .labelColor
        textView.textStorage?.setAttributedString(NSAttributedString(string: state.text, attributes: Self.attributes(color: color)))
        textView.setSelectedRange(NSRange(location: 0, length: 0))

        let textSize = measuredTextSize()
        let padding = Self.padding
        let contentHeight = min(textSize.height, maxHeight - padding.top - padding.bottom)
        let size = CGSize(
            width: ceil(textSize.width) + padding.left + padding.right,
            height: ceil(contentHeight) + padding.top + padding.bottom
        )

        scrollView.hasVerticalScroller = textSize.height > contentHeight
        scrollView.frame = NSRect(x: padding.left, y: padding.bottom, width: ceil(textSize.width), height: ceil(contentHeight))
        textView.frame = NSRect(x: 0, y: 0, width: ceil(textSize.width), height: ceil(textSize.height))
        textView.scroll(.zero)
        return size
    }

    override func layout() {
        super.layout()
        background.frame = bounds
        background.maskImage = Self.roundedMask(cornerRadius: Self.cornerRadius)
    }

    /// Layer colors don't follow light/dark mode on their own.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        effectiveAppearance.performAsCurrentDrawingAppearance {
            background.layer?.borderColor = NSColor.separatorColor.cgColor
        }
    }

    // MARK: - Private

    private func configureBackground() {
        wantsLayer = true
        background.material = .popover
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = Self.cornerRadius
        background.layer?.borderWidth = 0.5
        background.layer?.borderColor = NSColor.separatorColor.cgColor
        addSubview(background)
    }

    private func configureTextView() {
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.drawsBackground = false
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = false
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.setAccessibilityLabel("Translation")

        scrollView.documentView = textView
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        background.addSubview(scrollView)
    }

    private func measuredTextSize() -> CGSize {
        guard let container = textView.textContainer, let layoutManager = textView.layoutManager else { return .zero }
        let maxTextWidth = Self.maxWidth - Self.padding.left - Self.padding.right
        container.containerSize = NSSize(width: maxTextWidth, height: .greatestFiniteMagnitude)
        layoutManager.ensureLayout(for: container)
        let used = layoutManager.usedRect(for: container)
        container.containerSize = NSSize(width: ceil(used.width), height: .greatestFiniteMagnitude)
        return CGSize(width: max(used.width, 1), height: max(used.height, 1))
    }

    private static func attributes(color: NSColor) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3
        return [
            .font: NSFont.systemFont(ofSize: fontSize),
            .foregroundColor: color,
            .paragraphStyle: paragraph,
        ]
    }

    /// Stretchable rounded-rect mask, the standard way to round an `NSVisualEffectView`.
    private static func roundedMask(cornerRadius: CGFloat) -> NSImage {
        let edge = cornerRadius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: cornerRadius, left: cornerRadius, bottom: cornerRadius, right: cornerRadius)
        image.resizingMode = .stretch
        return image
    }
}
