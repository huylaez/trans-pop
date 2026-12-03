import Foundation

/// What changed between a text and its rewrite, for marking the changes in the popup.
///
/// Compares words (with the whitespace and punctuation between them as their own tokens);
/// Chinese and Japanese characters are compared one by one, since those languages don't separate
/// words with spaces. Neighbouring removals and insertions, and the spaces between them, are
/// merged into one replacement, so "come in this" → "make it that" reads as one change.
nonisolated enum TextDiff {
    enum Segment: Equatable, Sendable {
        case same(String)
        case removed(String)
        case added(String)
    }

    static func segments(from old: String, to new: String) -> [Segment] {
        let oldTokens = tokens(old), newTokens = tokens(new)
        let difference = newTokens.difference(from: oldTokens)
        var removed = Set<Int>(), inserted = Set<Int>()
        for change in difference {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }

        var raw: [Segment] = []
        var i = 0, j = 0
        while i < oldTokens.count || j < newTokens.count {
            if i < oldTokens.count, removed.contains(i) {
                raw.append(.removed(oldTokens[i])); i += 1
            } else if j < newTokens.count, inserted.contains(j) {
                raw.append(.added(newTokens[j])); j += 1
            } else if i < oldTokens.count {
                raw.append(.same(oldTokens[i])); i += 1; j += 1
            } else {
                // Unreachable for a valid difference; keep any rest as added.
                raw.append(.added(newTokens[j])); j += 1
            }
        }
        return merged(raw)
    }

    /// Number of separate changes (each replacement, removal or insertion counts once).
    static func changeCount(_ segments: [Segment]) -> Int {
        var count = 0
        var inChange = false
        for segment in segments {
            if case .same = segment {
                inChange = false
            } else if !inChange {
                count += 1
                inChange = true
            }
        }
        return count
    }

    // MARK: - Tokens

    private enum TokenKind { case word, space }

    /// Words (letters, digits, apostrophes inside words), runs of whitespace, and single
    /// punctuation marks and CJK characters. Joining the tokens gives back the text.
    static func tokens(_ text: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var kind: TokenKind?

        func flush() {
            if !current.isEmpty { tokens.append(current) }
            current = ""
            kind = nil
        }

        for character in text {
            let next: TokenKind
            if character.isWhitespace {
                next = .space
            } else if isCJK(character) {
                flush()
                tokens.append(String(character))
                continue
            } else if character.isLetter || character.isNumber
                        || ((character == "'" || character == "’") && kind == .word) {
                next = .word
            } else {
                flush()
                tokens.append(String(character))
                continue
            }
            if next != kind { flush() }
            current.append(character)
            kind = next
        }
        flush()
        return tokens
    }

    private static func isCJK(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first?.value else { return false }
        switch scalar {
        case 0x3040...0x30FF, // Hiragana, Katakana
             0x3400...0x4DBF, // CJK Extension A
             0x4E00...0x9FFF, // CJK Unified Ideographs
             0xF900...0xFAFF, // CJK Compatibility Ideographs
             0xFF66...0xFF9F, // Half-width Katakana
             0x20000...0x2FA1F: // CJK Extensions B and later
            return true
        default:
            return false
        }
    }

    // MARK: - Merging

    /// Joins each run of removals and insertions (with whitespace-only text between them) into at
    /// most one removal followed by one insertion.
    private static func merged(_ raw: [Segment]) -> [Segment] {
        var result: [Segment] = []
        var index = 0
        while index < raw.count {
            if case .same(let text) = raw[index] {
                appendSame(text, to: &result)
                index += 1
                continue
            }
            var removed = "", added = ""
            scan: while index < raw.count {
                switch raw[index] {
                case .removed(let text):
                    removed += text
                case .added(let text):
                    added += text
                case .same(let text) where text.allSatisfy(\.isWhitespace) && isChange(raw[safe: index + 1]):
                    removed += text
                    added += text
                case .same:
                    break scan
                }
                index += 1
            }
            // Whitespace both sides start or end with is unchanged text, not part of the change.
            var leading = "", trailing = ""
            if !removed.isEmpty, !added.isEmpty {
                while let r = removed.first, let a = added.first, r == a, r.isWhitespace, removed.count > 1, added.count > 1 {
                    leading.append(r); removed.removeFirst(); added.removeFirst()
                }
                while let r = removed.last, let a = added.last, r == a, r.isWhitespace, removed.count > 1, added.count > 1 {
                    trailing.insert(r, at: trailing.startIndex); removed.removeLast(); added.removeLast()
                }
            }
            if !leading.isEmpty { appendSame(leading, to: &result) }
            if !removed.isEmpty { result.append(.removed(removed)) }
            if !added.isEmpty { result.append(.added(added)) }
            if !trailing.isEmpty { appendSame(trailing, to: &result) }
        }
        return result
    }

    private static func appendSame(_ text: String, to segments: inout [Segment]) {
        if case .same(let previous)? = segments.last {
            segments[segments.count - 1] = .same(previous + text)
        } else {
            segments.append(.same(text))
        }
    }

    private static func isChange(_ segment: Segment?) -> Bool {
        switch segment {
        case .removed?, .added?: true
        case .same?, nil: false
        }
    }
}

nonisolated private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
