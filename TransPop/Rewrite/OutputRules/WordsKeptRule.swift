import NaturalLanguage

/// At least `minimum` of the input's words must appear in the answer: catches answers ("what is
/// the capital of france" → "Paris"), followed instructions and rewrites. Words are compared
/// lowercased and without diacritics, so an accent fix ("toi" → "tôi") keeps the word.
///
/// A grammar fix changes the form of words, so a short sentence with two mistakes would keep too
/// few exact words even when fixed right ("you is the idioest" → "You are the idiot." keeps 2 of
/// 4). When the exact words fall short, an input word also counts as kept through another form of
/// it (the same lemma: is → are, went → gone, apple → apples) or a close spelling (a misspelled
/// word and its fix: idioest → idiot, buyed → buy). Exact words come first, so the lemma tagger
/// only runs for answers that would otherwise fail.
struct WordsKeptRule: OutputRule {
    var minimum: Double

    func failure(input: String, output: String) -> OutputFailure? {
        let inputWords = Self.words(input)
        guard !inputWords.isEmpty else { return nil }
        let outputWords = Set(Self.words(output))
        let kept = inputWords.filter(outputWords.contains).count
        if Double(kept) / Double(inputWords.count) >= minimum { return nil }
        return Self.shareKeptInAnyForm(input: input, output: output) >= minimum ? nil : .wordsChanged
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

    // MARK: - Other forms and close spellings

    /// A word and its lemma (nil when the tagger has none, as for a misspelled word), both folded.
    struct Form: Equatable {
        var word: String
        var lemma: String?
    }

    /// The share of the input's words found in the answer as the same word, the same lemma, or a
    /// close spelling of a word or lemma there.
    static func shareKeptInAnyForm(input: String, output: String) -> Double {
        let inputForms = forms(input)
        guard !inputForms.isEmpty else { return 1 }
        var outputKeys = Set<String>()
        for form in forms(output) {
            outputKeys.insert(form.word)
            if let lemma = form.lemma { outputKeys.insert(lemma) }
        }
        let kept = inputForms.filter { form in
            outputKeys.contains(form.word)
                || form.lemma.map(outputKeys.contains) == true
                || isCloseSpelling(form.word, toAnyOf: outputKeys)
        }.count
        return Double(kept) / Double(inputForms.count)
    }

    /// Words with their lemmas (`NLTagger`, the text's own language).
    static func forms(_ text: String) -> [Form] {
        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = text
        var result: [Form] = []
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lemma,
                             options: [.omitWhitespace, .omitPunctuation, .omitOther]) { tag, range in
            let lemma = tag.map { fold($0.rawValue) }.flatMap { $0.isEmpty ? nil : $0 }
            result.append(Form(word: fold(String(text[range])), lemma: lemma))
            return true
        }
        return result
    }

    /// A misspelling and its fix: words of at least 4 letters, at most 2 edits apart.
    static func isCloseSpelling(_ word: String, toAnyOf candidates: Set<String>) -> Bool {
        let letters = Array(word)
        guard letters.count >= 4 else { return false }
        return candidates.contains { candidate in
            abs(candidate.count - letters.count) <= 2 && editDistance(letters, Array(candidate), limit: 2) <= 2
        }
    }

    /// Levenshtein distance, stopping early once every path is over `limit` (returns `limit + 1`).
    static func editDistance(_ a: [Character], _ b: [Character], limit: Int) -> Int {
        if a.isEmpty || b.isEmpty { return max(a.count, b.count) }
        var previous = Array(0...b.count)
        var current = [Int](repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            current[0] = i
            var rowMinimum = current[0]
            for j in 1...b.count {
                let substitution = previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1)
                current[j] = min(substitution, previous[j] + 1, current[j - 1] + 1)
                rowMinimum = min(rowMinimum, current[j])
            }
            if rowMinimum > limit { return limit + 1 }
            swap(&previous, &current)
        }
        return previous[b.count]
    }
}
