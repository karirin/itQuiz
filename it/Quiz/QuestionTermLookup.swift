import Foundation

/// 問題文の表記を保ったまま用語集の範囲を特定する。長い用語を優先し、重複を避ける。
enum QuestionTermLookup {
    struct Match {
        let range: NSRange
        let term: GlossaryTerm
    }

    static func matches(in text: String, terms: [GlossaryTerm] = Glossary.all) -> [Match] {
        var occupied = IndexSet()
        var matches: [Match] = []
        let sorted = terms.sorted {
            if $0.term.utf16.count != $1.term.utf16.count {
                return $0.term.utf16.count > $1.term.utf16.count
            }
            return $0.id < $1.id
        }
        for term in sorted where !term.term.isEmpty {
            var search = text.startIndex..<text.endIndex
            while let found = text.range(of: term.term, options: [.caseInsensitive, .widthInsensitive], range: search) {
                let range = NSRange(found, in: text)
                if !occupied.intersects(integersIn: range.location..<NSMaxRange(range)),
                   hasWordBoundaries(found, in: text, term: term.term) {
                    occupied.insert(integersIn: range.location..<NSMaxRange(range))
                    matches.append(Match(range: range, term: term))
                }
                search = found.upperBound..<text.endIndex
            }
        }
        return matches.sorted { $0.range.location < $1.range.location }
    }

    /// 選択肢・解説にある概念や、それを説明する用語はヒントになるため開かない。
    /// 正解の選択肢だけを除外すると、下線の有無から消去法で答えが分かるため全選択肢を扱う。
    static func excludedTermIDs(for question: QuizQuestion, terms: [GlossaryTerm] = Glossary.all) -> Set<String> {
        guard question.hasValidAnswer, !question.explanation.isEmpty else {
            return Set(terms.map(\.id))
        }
        let answerTexts = question.choices + [question.explanation]
        let testedTerms = answerTexts.flatMap { matches(in: $0, terms: terms).map(\.term) }
        var excluded = Set(testedTerms.map(\.id))
        for match in matches(in: question.question, terms: terms) {
            let term = match.term
            let suffix = (question.question as NSString).substring(from: NSMaxRange(match.range))
            // 「DNSの役割」など、解説が略称を繰り返さない設問も対象にする。
            let asksMeaning = suffix.range(of:
                #"^(?:[「」『』）)\s]|[（(][^）)]*[）)])*(?:とは|の(?:主な)?(?:意味|説明|役割|目的|機能|特徴|定義|仕組み|しくみ|働き|はたらき))"#,
                options: .regularExpression) != nil
            let definition = term.summary + "\n" + term.detail
            // 定義を開くだけで、選択肢の用語・説明が読める場合も対象外。
            if asksMeaning || !matches(in: definition, terms: testedTerms).isEmpty
                || question.choices.contains(where: { choice in
                    let normalized = choice.trimmingCharacters(in: .whitespacesAndNewlines)
                    return normalized.count >= 2 && definition.range(of: normalized,
                        options: [.caseInsensitive, .widthInsensitive]) != nil
                }) {
                excluded.insert(term.id)
            }
        }
        return excluded
    }

    private static func hasWordBoundaries(_ range: Range<String.Index>, in text: String, term: String) -> Bool {
        let before = range.lowerBound > text.startIndex ? text[text.index(before: range.lowerBound)] : nil
        let after = range.upperBound < text.endIndex ? text[range.upperBound] : nil
        func isIdentifier(_ character: Character?) -> Bool {
            guard let character else { return false }
            let halfwidth = String(character).applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? String(character)
            return halfwidth.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || $0 == "_") }
        }
        func isKatakana(_ character: Character?) -> Bool {
            guard let character else { return false }
            return character.unicodeScalars.allSatisfy { (0x30A1...0x30FA).contains($0.value) || $0.value == 0x30FC }
        }
        if term.first?.isASCII == true, isIdentifier(before) { return false }
        if term.last?.isASCII == true, isIdentifier(after) { return false }
        if isKatakana(term.first), isKatakana(before) { return false }
        if isKatakana(term.last), isKatakana(after) { return false }
        return true
    }
}
