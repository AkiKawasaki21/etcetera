import Foundation

/// A piece of text whose shape says what it is.
enum TokenKind: Hashable, Sendable, CaseIterable {
    case date, amount, number, time, email, code
}

struct Token: Hashable, Sendable {
    let kind: TokenKind
    let range: Range<String.Index>
}

/// Finds dates, amounts, codes and so on in a text.
enum TokenScanner {
    static func tokens(in text: String) -> [Token] {
        let tokens = TokenKind.allCases.flatMap { kind in
            matches(of: pattern(for: kind), in: text).map { Token(kind: kind, range: $0) }
        }
        // The 85.00 in -$85.00 is not a number of its own: reading it alone would lose the sign.
        let amounts = tokens.filter { $0.kind == .amount }.map(\.range)
        return tokens.filter { token in
            token.kind != .number || !amounts.contains { $0 != token.range && $0.overlaps(token.range) }
        }
    }

    /// Whether the whole text is one token of this kind.
    static func matches(_ text: String, kind: TokenKind) -> Bool {
        matches(of: pattern(for: kind), in: text).first == text.startIndex..<text.endIndex
    }

    private static func matches(of pattern: NSRegularExpression, in text: String) -> [Range<String.Index>] {
        pattern.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text) }
    }

    private static func pattern(for kind: TokenKind) -> NSRegularExpression {
        switch kind {
        case .date: date
        case .amount: amount
        case .number: number
        case .time: time
        case .email: email
        case .code: code
        }
    }

    private static let digits = #"\d{1,3}(?:,\d{3})+(?:\.\d+)?|\d{1,3}(?:\.\d{3})+,\d+|\d+(?:[.,]\d+)?"#
    private static let currency = #"(?:[$€£¥₹]|\b(?:USD|EUR|GBP|CAD|AUD|CHF|JPY|RSD|SEK|NOK|DKK|PLN|INR)\b)"#
    private static let months =
        #"(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|June?|July?|Aug(?:ust)?|Sept?(?:ember)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)"#

    private static let date = compile(
        #"(?<![\w-])(?:\d{4}[-/.]\d{1,2}[-/.]\d{1,2}|\d{1,2}[-/.]\d{1,2}[-/.](?:\d{4}|\d{2})|"#
            + months + #"\.? \d{1,2}(?:st|nd|rd|th)?,? \d{4}|\d{1,2}(?:st|nd|rd|th)?[ -]"# + months + #"\.?,?[ -]\d{4})(?![\w-])"#)
    /// Marked with a currency, or written with two decimals.
    private static let amount = compile(
        #"\([$€£¥₹] ?(?:"# + digits + #")\)|[-−]?"# + currency + #" ?[-−]?(?:"# + digits
            + #")(?![\d])|(?<![\w.,/-])[-−]?(?:"# + digits + #") ?"# + currency
            + #"|(?<![\w.,/:-])[-−]?(?:\d{1,3}(?:,\d{3})+|\d+)\.\d{2}(?![\w./:-]*\w)"#)
    private static let number = compile(#"(?<![\w.,])[-−]?(?:"# + digits + #")(?![\w])"#)
    private static let time = compile(#"(?<![\d:])\d{1,2}:\d{2}(?::\d{2})?(?: ?[AaPp][Mm]\b)?(?![\d:])"#)
    private static let email = compile(#"(?<![\w.+-])[\w.+-]+@[\w-]+(?:\.[\w-]+)+"#)
    /// Letters and digits together, such as `MF-2041` or `INV/2026/003`.
    private static let code = compile(
        #"(?<![\w@.#/-])(?=[\w#/-]*\d)(?=[\w#/-]*[A-Za-z#/-])[A-Za-z0-9#]+(?:[-/_][A-Za-z0-9]+)*(?![\w@])"#)

    private static func compile(_ pattern: String) -> NSRegularExpression {
        do {
            return try NSRegularExpression(pattern: pattern)
        } catch {
            preconditionFailure("Invalid token pattern \(pattern): \(error)")
        }
    }
}
