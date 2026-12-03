import NaturalLanguage

/// At least `minimum` of the input's words must appear in the answer: catches answers ("what is
/// the capital of france" → "Paris"), followed instructions and rewrites. Words are compared
/// lowercased and without diacritics, so an accent fix ("toi" → "tôi") keeps the word.
struct WordsKeptRule: OutputRule {
    var minimum: Double

    func failure(input: String, output: String) -> OutputFailure? {
        let inputWords = Self.words(input)
        guard !inputWords.isEmpty else { return nil }
        let outputWords = Set(Self.words(output))
        let kept = inputWords.filter(outputWords.contains).count
        return Double(kept) / Double(inputWords.count) < minimum ? .wordsChanged : nil
    }

    /// `NLTokenizer` also splits languages written without spaces.
    static func words(_ text: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text
        var result: [String] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            result.append(fold(String(text[range])))
            return true
        }
        return result
    }

    static func fold(_ word: String) -> String {
        word.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "đ", with: "d")
    }
}
