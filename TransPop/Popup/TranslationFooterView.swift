import SwiftUI

/// The row under a translation from the action menu: Copy and Replace, and "Dictionary" on the
/// right for a single word with dictionary data. ⌥D's own popup keeps its single link instead.
struct TranslationFooterView: View {
    /// Fixed width; nil to measure the ideal width.
    var width: CGFloat?
    var hasDictionary: Bool
    var onCopy: () -> Void
    var onReplace: () -> Void
    var onDictionary: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button("Copy", action: onCopy)
                .buttonStyle(.link)
                .accessibilityLabel("Copy the translation")
            Button("Replace", action: onReplace)
                .buttonStyle(.link)
                .accessibilityLabel("Replace the selection with the translation")
            Spacer(minLength: 16)
            if hasDictionary {
                Button(action: onDictionary) {
                    HStack(spacing: 3) {
                        Text("Dictionary")
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                    }
                }
                .buttonStyle(.link)
                .accessibilityLabel("Show dictionary")
            }
        }
        .font(.system(size: 12))
        .frame(width: width, alignment: .leading)
    }
}
