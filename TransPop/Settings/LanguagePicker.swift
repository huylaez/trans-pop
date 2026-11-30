import SwiftUI

/// A Settings row whose button opens a searchable list of languages.
///
/// Search matches the English name, the language's own name ("Tiếng Việt", "日本語") and its code,
/// ignoring case and accents. Return picks the first match; Esc closes the list.
struct LanguagePicker: View {
    let title: String
    let selection: SourceLanguage
    /// Offer "Detect language" at the top (only for "Translate from").
    let includesDetect: Bool
    let onSelect: (SourceLanguage) -> Void

    @State private var isOpen = false

    var body: some View {
        LabeledContent(title) {
            Button {
                isOpen = true
            } label: {
                HStack(spacing: 6) {
                    Text(selection.displayName)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("\(title): \(selection.displayName)")
            .popover(isPresented: $isOpen, arrowEdge: .bottom) {
                LanguageSearchList(selection: selection, includesDetect: includesDetect) { choice in
                    isOpen = false
                    onSelect(choice)
                }
            }
        }
    }
}

private struct LanguageSearchList: View {
    let selection: SourceLanguage
    let includesDetect: Bool
    let onSelect: (SourceLanguage) -> Void

    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var results: [SourceLanguage] {
        let languages = Language.sortedByName.filter { $0.matches(query) }.map(SourceLanguage.language)
        let detectMatches = query.isEmpty
            || SourceLanguage.auto.displayName.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        return (includesDetect && detectMatches ? [.auto] : []) + languages
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Search languages", text: $query)
                .textFieldStyle(.roundedBorder)
                .focused($searchFocused)
                .onSubmit {
                    if let first = results.first { onSelect(first) }
                }
                .padding(8)

            Divider()

            if results.isEmpty {
                Text("No languages match “\(query)”.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(results, id: \.self) { item in
                                row(item).id(item)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .onAppear { proxy.scrollTo(selection, anchor: .center) }
                }
            }
        }
        .frame(width: 300, height: 360)
        .onAppear { searchFocused = true }
    }

    private func row(_ item: SourceLanguage) -> some View {
        Button {
            onSelect(item)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .semibold))
                    .opacity(item == selection ? 1 : 0)
                    .frame(width: 12)
                Text(item.displayName)
                Spacer()
                if let language = item.language, language.nativeName != language.displayName {
                    Text(language.nativeName)
                        .foregroundStyle(.secondary)
                }
            }
            .font(.system(size: 13))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(LanguageRowStyle())
        .accessibilityAddTraits(item == selection ? .isSelected : [])
    }
}

/// Highlights the row under the pointer, like a menu item.
private struct LanguageRowStyle: ButtonStyle {
    @State private var isHovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(isHovering || configuration.isPressed ? Color.accentColor.opacity(0.18) : .clear)
                    .padding(.horizontal, 4)
            )
            .onHover { isHovering = $0 }
    }
}
