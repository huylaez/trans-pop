import SwiftUI

/// The row under a rewrite result: Copy and Replace on the left; the change count or
/// "Show changes" on the right; then the note, if any, with its link.
struct RewriteFooterView: View {
    var presentation: RewritePresentation
    /// Fixed width; nil to measure the ideal width.
    var width: CGFloat?
    /// Replace is offered for selected text only (not for screen areas, not for ⌥D).
    var canReplace: Bool
    var onCopy: () -> Void
    var onReplace: () -> Void
    var onToggleChanges: () -> Void
    var onNoteLink: (RewritePresentation.NoteLink) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if presentation.hasChanges {
                HStack(spacing: 12) {
                    Button("Copy", action: onCopy)
                        .buttonStyle(.link)
                        .accessibilityLabel("Copy the corrected text")
                    if canReplace {
                        Button("Replace", action: onReplace)
                            .buttonStyle(.link)
                            .accessibilityLabel("Replace the selection with the corrected text")
                    }
                    Spacer(minLength: 16)
                    if presentation.canToggleChanges {
                        Button(presentation.toggleTitle, action: onToggleChanges)
                            .buttonStyle(.link)
                    } else {
                        Text(presentation.changeCountLabel)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if let note = presentation.note {
                if presentation.hasChanges { Divider() }
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.text)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let link = note.link {
                        Button { onNoteLink(link) } label: {
                            HStack(spacing: 3) {
                                Text(Self.title(for: link))
                                Image(systemName: "arrow.up.forward").font(.system(size: 9, weight: .semibold))
                            }
                        }
                        .buttonStyle(.link)
                    }
                }
            }
        }
        .font(.system(size: 12))
        .frame(width: width, alignment: .leading)
    }

    static func title(for link: RewritePresentation.NoteLink) -> String {
        switch link {
        case .appleIntelligenceSettings: "Open System Settings"
        }
    }

    /// Whether there is anything to show.
    static func isEmpty(for presentation: RewritePresentation) -> Bool {
        !presentation.hasChanges && presentation.note == nil
    }
}
