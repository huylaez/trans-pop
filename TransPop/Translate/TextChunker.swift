import NaturalLanguage

/// Splits long text into pieces of at most `maxLength` characters, at paragraph and sentence
/// boundaries where possible, so each piece can be translated on its own.
nonisolated enum TextChunker {
    /// Pieces at most this long are sent as one request.
    static let defaultMaxLength = 4500

    /// Concatenating the pieces gives back `text` exactly.
    static func chunks(_ text: String, maxLength: Int = defaultMaxLength) -> [String] {
        precondition(maxLength > 0)
        guard text.count > maxLength else { return [text] }

        var chunks: [String] = []
        var current = ""
        for unit in units(of: text, maxLength: maxLength) {
            if current.count + unit.count > maxLength, !current.isEmpty {
                chunks.append(current)
                current = ""
            }
            current += unit
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks
    }

    /// Whole paragraphs (split at blank lines), grouped up to `maxLength`; a paragraph longer than
    /// that is split at sentences like `chunks`. Concatenating the pieces gives back `text` exactly.
    static func paragraphChunks(_ text: String, maxLength: Int = defaultMaxLength) -> [String] {
        precondition(maxLength > 0)
        let paragraphs = text.components(separatedBy: "\n\n")
        var units: [String] = []
        for (index, paragraph) in paragraphs.enumerated() {
            let unit = index < paragraphs.count - 1 ? paragraph + "\n\n" : paragraph
            if unit.count > maxLength {
                units += chunks(unit, maxLength: maxLength)
            } else if !unit.isEmpty {
                units.append(unit)
            }
        }
        var pieces: [String] = []
        var current = ""
        for unit in units {
            if current.count + unit.count > maxLength, !current.isEmpty {
                pieces.append(current)
                current = ""
            }
            current += unit
        }
        if !current.isEmpty { pieces.append(current) }
        return pieces
    }

    /// Sentences (with their trailing whitespace); a sentence longer than `maxLength` is split
    /// further at whitespace, and as a last resort at `maxLength` characters.
    private static func units(of text: String, maxLength: Int) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        var sentences: [String] = []
        var lastEnd = text.startIndex
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            // Keep any text between tokens (whitespace, newlines) attached to the previous sentence.
            if range.lowerBound > lastEnd, !sentences.isEmpty {
                sentences[sentences.count - 1] += text[lastEnd..<range.lowerBound]
            } else if range.lowerBound > lastEnd {
                sentences.append(String(text[lastEnd..<range.lowerBound]))
            }
            sentences.append(String(text[range]))
            lastEnd = range.upperBound
            return true
        }
        if lastEnd < text.endIndex {
            if sentences.isEmpty {
                sentences.append(String(text[lastEnd...]))
            } else {
                sentences[sentences.count - 1] += text[lastEnd...]
            }
        }
        return sentences.flatMap { $0.count > maxLength ? splitLong($0, maxLength: maxLength) : [$0] }
    }

    private static func splitLong(_ sentence: String, maxLength: Int) -> [String] {
        var pieces: [String] = []
        var rest = Substring(sentence)
        while rest.count > maxLength {
            let limit = rest.index(rest.startIndex, offsetBy: maxLength)
            let cut = rest[..<limit].lastIndex(where: \.isWhitespace).map { rest.index(after: $0) } ?? limit
            let end = cut > rest.startIndex ? cut : limit
            pieces.append(String(rest[..<end]))
            rest = rest[end...]
        }
        if !rest.isEmpty { pieces.append(String(rest)) }
        return pieces
    }
}
