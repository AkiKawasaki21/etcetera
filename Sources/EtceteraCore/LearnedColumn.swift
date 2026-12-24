/// Why a value deserves a second look before it goes in.
public enum Concern: Hashable, Sendable {
    /// Nothing on the page matches what was learned.
    case missing
    /// Equally good readings disagree. Holds the other values.
    case ambiguous([String])
    /// The value was found, but looks unlike the examples.
    case unfamiliar(Difference)

    public enum Difference: Hashable, Sendable {
        case currency(String)
        case negative
        case shape
    }
}

public struct PredictedValue: Hashable, Sendable {
    public let text: String?
    /// Where in the document's text the value was found.
    public let source: Range<String.Index>?
    public let concern: Concern?
}

/// What was learned about one column: the best program, plus rivals that explain the examples about as well.
///
/// Rivals are the safety net. Where they agree, the examples pin the answer down.
/// Where they disagree, two examples were not enough and the person should look.
public struct LearnedColumn: Sendable {
    /// How much worse a rival may be and still get a say.
    private static let rivalMargin = 0.45
    private static let mostRivals = 60

    private let programs: [Program]
    private let expectations: Expectations

    public init?(examples: [Example]) {
        let ranked = ProgramSearch.programs(for: examples)
        guard let best = ranked.first else { return nil }
        programs = Array(ranked.prefix { $0.cost <= best.cost + Self.rivalMargin }.prefix(Self.mostRivals))
        expectations = Expectations(
            examples.enumerated().compactMap { index, example in
                best.run(on: example.document, position: example.position ?? index)
                    .flatMap { Reading($0, in: example.document) }
            })
    }

    /// Whether values come from the documents, rather than being a constant or a running number.
    public var readsDocument: Bool { programs[0].readsDocument }

    public var summary: String { programs[0].summary }

    public func predict(_ document: SourceDocument, position: Int) -> PredictedValue {
        let outputs = programs.map { $0.run(on: document, position: position) }
        guard let chosen = outputs.compactMap(\.self).first else {
            return PredictedValue(text: nil, source: nil, concern: .missing)
        }
        let source = chosen.span.flatMap { $0.field == .body ? $0.range : nil }
        let concern = disagreement(with: chosen, among: outputs)
            ?? Reading(chosen, in: document).flatMap(expectations.difference).map(Concern.unfamiliar)
        return PredictedValue(text: chosen.text, source: source, concern: concern)
    }

    private func disagreement(with chosen: Program.Output, among outputs: [Program.Output?]) -> Concern? {
        let others = outputs.compactMap(\.self).map(\.text).filter { !Self.isSameValue($0, chosen.text) }
        guard !others.isEmpty || outputs[0] == nil else { return nil }
        return .ambiguous(others.reduce(into: []) { if !$0.contains($1) { $0.append($1) } })
    }

    /// `1,284.50` and `1284.5` are the same answer written two ways.
    private static func isSameValue(_ first: String, _ second: String) -> Bool {
        if first == second { return true }
        if let first = Amount(first), let second = Amount(second) { return first.hasSameValue(as: second) }
        guard let first = CalendarDay(first, order: .monthFirst) else { return false }
        return first == CalendarDay(second, order: .monthFirst)
    }
}

/// A value as it stands on the page.
private struct Reading: Sendable {
    let raw: String
    /// Whether something right next to it would change what a number means: `85.00-`, `1.2M`, `1 234,50`.
    let hasMeaningfulNeighbour: Bool

    init?(_ output: Program.Output, in document: SourceDocument) {
        guard let raw = output.raw, let span = output.span else { return nil }
        self.raw = raw
        let text = span.field == .body ? document.text : document.name
        let before = text[..<span.range.lowerBound].suffix(2), after = text[span.range.upperBound...].prefix(5)
        hasMeaningfulNeighbour =
            before.contains(/(?:[-−(] ?|\d[ '’.,])$/) || after.contains(/^(?:\)| ?[-−](?!\S)| ?(?:CR|DR)\b|[KMBkmb]\b|[.,'’]\d| \d{3}(?!\d))/)
    }
}

/// What the examples looked like on the page.
private struct Expectations: Sendable {
    private let kind: TokenKind?
    private let symbols: Set<String?>
    private let decimalMarks: Set<Character>
    private let allowsNeighbours: Bool
    private let allowsNegative: Bool
    private let alwaysHasDigits: Bool
    private let areShortCodes: Bool
    private let areWhole: Bool

    /// Grades, sizes and other codes of up to three characters.
    private static let shortCode = 3

    init(_ readings: [Reading]) {
        let examples = readings.map(\.raw)
        allowsNeighbours = readings.contains(where: \.hasMeaningfulNeighbour)
        kind = examples.isEmpty ? nil : TokenKind.allCases.first { kind in
            examples.allSatisfy { TokenScanner.matches($0, kind: kind) }
        }
        let amounts = examples.compactMap(Amount.init)
        symbols = Set(amounts.map(\.symbol))
        decimalMarks = Set(amounts.compactMap(\.decimalMark))
        allowsNegative = amounts.contains(where: \.isNegative)
        alwaysHasDigits = !examples.isEmpty && examples.allSatisfy { $0.contains(where: \.isNumber) }
        areShortCodes = !examples.isEmpty && examples.allSatisfy { $0.count <= Self.shortCode }
        areWhole = examples.allSatisfy(Self.hasClosedBrackets)
    }

    func difference(_ reading: Reading) -> Concern.Difference? {
        let raw = reading.raw
        if areWhole, !Self.hasClosedBrackets(raw) { return .shape }
        if alwaysHasDigits, !raw.contains(where: \.isNumber) { return .shape }
        guard let kind else {
            return areShortCodes && raw.count > 3 * Self.shortCode ? .shape : nil
        }
        if kind == .amount || kind == .number, let amount = Amount(raw) {
            if amount.isNegative, !allowsNegative { return .negative }
            if reading.hasMeaningfulNeighbour, !allowsNeighbours { return .shape }
            if !hasFamiliarFraction(amount) { return .shape }
            guard !symbols.contains(amount.symbol) else { return nil }
            return amount.symbol.map(Concern.Difference.currency) ?? .shape
        }
        return TokenScanner.matches(raw, kind: kind) ? nil : .shape
    }

    /// `12.000` is twelve thousand to someone who writes `1.284,50`.
    private func hasFamiliarFraction(_ amount: Amount) -> Bool {
        guard let mark = amount.decimalMark else { return true }
        return decimalMarks.isEmpty ? amount.fraction.count != 3 : decimalMarks.contains(mark)
    }

    private static func hasClosedBrackets(_ text: String) -> Bool {
        text.count { $0 == "(" } == text.count { $0 == ")" }
    }
}
