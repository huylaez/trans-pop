import SwiftUI

/// The action menu drawn inside the popup panel: one row per action with its key on the right,
/// the highlighted row in the accent color, dimmed rows when there is no selection.
struct ActionMenuView: View {
    var model: ActionMenuModel
    var onHover: (Int) -> Void
    var onChoose: (AppAction) -> Void

    static let width: CGFloat = 262

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let hint = model.hint {
                Text(hint)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.top, 3)
                    .padding(.bottom, 4)
            }
            ForEach(Array(model.items.enumerated()), id: \.offset) { index, item in
                if index == model.areaStart, index > 0 {
                    Divider().padding(.horizontal, 10).padding(.vertical, 5)
                }
                row(item, index: index)
            }
        }
        .padding(5)
        .frame(width: Self.width, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("TransPop actions")
    }

    private func row(_ item: ActionMenuModel.Item, index: Int) -> some View {
        let highlighted = model.isHighlighted(index) && item.isEnabled
        return HStack {
            Text(item.title)
            Spacer(minLength: 12)
            Text(item.action.menuKeyLabel)
                .font(.system(size: 12))
                .foregroundStyle(highlighted ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.tertiary))
        }
        .font(.system(size: 13))
        .foregroundStyle(item.isEnabled ? (highlighted ? AnyShapeStyle(.white) : AnyShapeStyle(.primary)) : AnyShapeStyle(.tertiary))
        .padding(.horizontal, 10)
        .frame(height: 24)
        .background(
            RoundedRectangle(cornerRadius: 5)
                .fill(highlighted ? Color.accentColor : .clear)
        )
        .contentShape(Rectangle())
        .onHover { inside in if inside { onHover(index) } }
        .onTapGesture { if item.isEnabled { onChoose(item.action) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.title)
        .accessibilityHint("Key \(item.action.menuKeyLabel)")
        .accessibilityAddTraits(.isButton)
        .disabled(!item.isEnabled)
    }
}
