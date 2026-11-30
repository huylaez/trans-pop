import SwiftUI

/// Expanded popup for a single word: translation, collapse button, word + phonetics + speaker,
/// other translations and definitions.
struct DictionaryView: View {
    static let width: CGFloat = 400
    static let maxAlternativesPerPartOfSpeech = 4
    static let maxDefinitionsPerPartOfSpeech = 2
    static let maxPartsOfSpeech = 3

    let translation: String
    let word: WordInfo
    let onCollapse: () -> Void
    let onSpeak: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Same position and size as the collapsed popup, so the toggle button doesn't move.
            VStack(alignment: .leading, spacing: 2) {
                Text(translation)
                    .font(.system(size: PopupContentView.fontSize))
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: onCollapse) {
                    HStack(spacing: 4) {
                        Text("Show less")
                        Image(systemName: "chevron.up").font(.system(size: 9, weight: .semibold))
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(Color(nsColor: .linkColor))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hide dictionary")
            }

            Divider()

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(word.source)
                    .font(.system(size: 17, weight: .semibold))
                    .textSelection(.enabled)
                if let phonetic = word.phonetic {
                    Text(phonetic)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                Button(action: onSpeak) {
                    Image(systemName: "speaker.wave.2")
                        .font(.system(size: 12))
                        .frame(width: 24, height: 24)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Play pronunciation of \(word.source)")
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
            }

            if !alternativeGroups.isEmpty {
                Divider()
                section("Other translations") {
                    Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 7) {
                        ForEach(Array(alternativeGroups.flatMap(\.items).enumerated()), id: \.offset) { _, item in
                            GridRow {
                                Text(item.term)
                                    .font(.system(size: 14))
                                    .textSelection(.enabled)
                                Text(item.partOfSpeech)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                chips(item.backTranslations)
                            }
                        }
                    }
                }
            }

            if !definitionGroups.isEmpty {
                Divider()
                section("Definitions") {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(definitionGroups, id: \.partOfSpeech) { group in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(group.partOfSpeech)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Color(nsColor: .linkColor))
                                ForEach(Array(group.items.enumerated()), id: \.offset) { _, definition in
                                    // One bullet per meaning; the example hangs under its gloss.
                                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                                        Text("•")
                                            .font(.system(size: 13))
                                            .foregroundStyle(.secondary)
                                            .accessibilityHidden(true)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(definition.gloss)
                                                .font(.system(size: 13))
                                                .textSelection(.enabled)
                                                .fixedSize(horizontal: false, vertical: true)
                                            if let example = definition.example {
                                                Text("“\(example)”")
                                                    .font(.system(size: 12).italic())
                                                    .foregroundStyle(.secondary)
                                                    .fixedSize(horizontal: false, vertical: true)
                                            }
                                        }
                                    }
                                    .padding(.top, 2)
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(EdgeInsets(
            top: PopupContentView.padding.top,
            leading: PopupContentView.padding.left,
            bottom: 14,
            trailing: PopupContentView.padding.right
        ))
        .frame(width: Self.width, alignment: .leading)
    }

    // MARK: - Pieces

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            content()
        }
    }

    private func chips(_ words: [String]) -> some View {
        HStack(spacing: 4) {
            ForEach(words.prefix(3), id: \.self) { word in
                Text(word)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
            }
        }
    }

    // MARK: - Grouping

    private struct PartGroup<Item> {
        let partOfSpeech: String
        let items: [Item]
    }

    private var alternativeGroups: [PartGroup<WordInfo.Alternative>] {
        Self.grouped(word.alternatives, by: \.partOfSpeech, limit: Self.maxAlternativesPerPartOfSpeech)
    }

    private var definitionGroups: [PartGroup<WordInfo.Definition>] {
        Self.grouped(word.definitions, by: \.partOfSpeech, limit: Self.maxDefinitionsPerPartOfSpeech)
    }

    /// Groups by part of speech in first-seen order, keeping at most `limit` items per group.
    private static func grouped<Item>(_ items: [Item], by key: KeyPath<Item, String>, limit: Int) -> [PartGroup<Item>] {
        var order: [String] = []
        var buckets: [String: [Item]] = [:]
        for item in items {
            let partOfSpeech = item[keyPath: key]
            if buckets[partOfSpeech] == nil { order.append(partOfSpeech) }
            if buckets[partOfSpeech, default: []].count < limit {
                buckets[partOfSpeech, default: []].append(item)
            }
        }
        return order.prefix(maxPartsOfSpeech).map { PartGroup(partOfSpeech: $0, items: buckets[$0] ?? []) }
    }
}
