import Foundation

/// A number as a person writes it: `$1,284.50`, `(85.00)`, `1.284,50 €`.
///
/// Digits are kept as text, so money never passes through floating point.
struct Amount: Hashable, Sendable {
    let isNegative: Bool
    let whole: String
    let fraction: String
    /// The currency mark as written, such as `$` or `EUR`.
    let symbol: String?
    let groups: Bool
    /// The mark before the fraction, when there is one.
    let decimalMark: Character?

    init?(_ text: String) {
        var rest = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "−", with: "-")
        var isNegative = false
        if rest.hasPrefix("("), rest.hasSuffix(")") {
            isNegative = true
            rest = String(rest.dropFirst().dropLast())
        }
        let digits = CharacterSet(charactersIn: "0123456789")
        guard let first = rest.rangeOfCharacter(from: digits),
            let last = rest.rangeOfCharacter(from: digits, options: .backwards)
        else { return nil }

        let before = rest[..<first.lowerBound], after = rest[last.upperBound...]
        if before.contains("-") {
            guard !isNegative else { return nil }
            isNegative = true
        }
        let marks = [String(before.filter { $0 != "-" }), String(after)]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard marks.count <= 1, marks.allSatisfy(Self.isCurrency) else { return nil }
        guard let parts = Self.split(rest[first.lowerBound..<last.upperBound]) else { return nil }

        self.isNegative = isNegative
        self.symbol = marks.first
        (whole, fraction, groups, decimalMark) = parts
    }

    /// Equal in value, whatever the currency mark, grouping or trailing zeros.
    func hasSameValue(as other: Amount) -> Bool {
        isNegative == other.isNegative && Self.trimmingLeadingZeros(whole) == Self.trimmingLeadingZeros(other.whole)
            && Self.trimmingZeros(fraction) == Self.trimmingZeros(other.fraction)
    }

    func formatted(_ style: AmountStyle) -> String {
        let fraction = style.fraction == .trimmed ? Self.trimmingZeros(fraction) : fraction
        let mark = style.keepsSymbol ? symbol ?? "" : ""
        let spacing = mark.count > 1 ? " " : ""
        return (isNegative ? "-" : "") + mark + spacing
            + (style.groups ? Self.grouping(whole) : whole)
            + (fraction.isEmpty ? "" : "." + fraction)
    }

    private static func isCurrency(_ text: String) -> Bool {
        let codes: Set = ["USD", "EUR", "GBP", "CAD", "AUD", "CHF", "JPY", "RSD", "SEK", "NOK", "DKK", "PLN", "INR"]
        return codes.contains(text.uppercased()) || (text.count == 1 && "$€£¥₹".contains(text))
    }

    /// Splits `1,284.50` or `1.284,50` into whole and fraction digits.
    private static func split(
        _ text: Substring
    ) -> (whole: String, fraction: String, groups: Bool, decimalMark: Character?)? {
        guard text.allSatisfy({ ($0.isASCII && $0.isNumber) || $0 == "," || $0 == "." }) else { return nil }
        guard let separator = text.last(where: { $0 == "," || $0 == "." }) else {
            return (String(text), "", false, nil)
        }
        let pieces = text.split(separator: separator, omittingEmptySubsequences: false)
        let other: Character = separator == "," ? "." : ","
        let tail = pieces.last ?? ""
        let usesBoth = text.contains(other)
        // "12,000" groups thousands, "12,50" and "12.000" hold a fraction.
        let isFraction = usesBoth || (pieces.count == 2 && (separator == "." || tail.count != 3))
        let grouped = isFraction ? pieces.dropLast().joined() : String(text)
        let groups = grouped.split(separator: isFraction ? other : separator, omittingEmptySubsequences: false)
        guard pieces.count == 2 || !isFraction, !tail.isEmpty,
            groups.count == 1 || groups.dropFirst().allSatisfy({ $0.count == 3 }), !groups[0].isEmpty
        else { return nil }
        return (groups.joined(), isFraction ? String(tail) : "", groups.count > 1, isFraction ? separator : nil)
    }

    private static func trimmingZeros(_ digits: String) -> String {
        String(digits.reversed().drop { $0 == "0" }.reversed())
    }

    private static func trimmingLeadingZeros(_ digits: String) -> String {
        String(digits.drop { $0 == "0" })
    }

    private static func grouping(_ digits: String) -> String {
        let reversed = Array(digits.reversed())
        let chunks = stride(from: 0, to: reversed.count, by: 3).map {
            String(reversed[$0..<min($0 + 3, reversed.count)])
        }
        return String(chunks.joined(separator: ",").reversed())
    }
}

/// How a person likes to type amounts.
struct AmountStyle: Hashable, Sendable {
    enum Fraction: Hashable, Sendable { case asWritten, trimmed }

    let keepsSymbol: Bool
    let groups: Bool
    let fraction: Fraction
}
