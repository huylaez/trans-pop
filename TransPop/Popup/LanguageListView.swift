import SwiftUI

/// "Translate to…" in the popup panel: a search field and the languages, the recent ones first.
/// Typing filters; ↑ ↓ move; Return picks the highlighted language; Esc goes back to the menu
/// (the keys are handled by the popup controller).
struct LanguageListView: View {
    @Bindable var chooser: LanguageChooser
    var onChoose: (Language) -> Void

    static let size = CGSize(width: 270, height: 330)
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            TextField("Translate to…", text: $chooser.query)
                .textFieldStyle(.roundedBorder)
                .focused($searchFocused)
                .padding(8)
                .accessibilityLabel("Search languages")
            Divider()
            let sections = chooser.sections
            if sections.allSatisfy({ $0.languages.isEmpty }) {
                Text("No languages match “\(chooser.query)”.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(rowsWithOffsets(sections).enumerated()), id: \.offset) { _, entry in
                                switch entry {
                                case .header(let title):
                                    Text(title)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 12)
                                        .padding(.top, 6)
                                        .padding(.bottom, 2)
                                case .row(let index, let language):
                                    row(language, index: index).id(index)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .onChange(of: chooser.highlighted) { _, index in
                        proxy.scrollTo(index)
                    }
                }
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .onAppear { searchFocused = true }
    }

    private enum Entry {
        case header(String)
        case row(Int, Language)
    }

    private func rowsWithOffsets(_ sections: [LanguageChooser.Section]) -> [Entry] {
        var entries: [Entry] = []
        var index = 0
        for section in sections {
            if let title = section.title { entries.append(.header(title)) }
            for language in section.languages {
                entries.append(.row(index, language))
                index += 1
            }
        }
        return entries
    }

    private func row(_ language: Language, index: Int) -> some View {
        let highlighted = index == chooser.highlighted
        return HStack(spacing: 8) {
            Text(language.displayName)
            Spacer()
            if language.nativeName != language.displayName {
                Text(language.nativeName)
                    .foregroundStyle(highlighted ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(highlighted ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 5).fill(highlighted ? Color.accentColor : .clear))
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
        .onHover { if $0 { chooser.highlight(index) } }
        .onTapGesture { onChoose(language) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(language.displayName)
        .accessibilityAddTraits(highlighted ? [.isButton, .isSelected] : .isButton)
    }
}
