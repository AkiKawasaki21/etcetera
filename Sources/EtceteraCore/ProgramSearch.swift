import Foundation

/// One cell a person filled in, and the document it was about.
public struct Example: Sendable {
    let document: SourceDocument
    let value: String
    /// Where the person copied the value from, when that is known.
    let selection: Range<String.Index>?
    /// How many rows after the first example this one is. Defaults to its place in the list.
    let position: Int?

    public init(
        document: SourceDocument, value: String, selection: Range<String.Index>? = nil, position: Int? = nil
    ) {
        self.document = document
        self.value = value
        self.selection = selection
        self.position = position
    }
}

/// Lists every program that explains the first example and keeps those that explain all of them.
enum ProgramSearch {
    static func programs(for examples: [Example]) -> [Program] {
        guard let first = examples.first, examples.count >= 2 else { return [] }
        let candidates = targets(in: first).flatMap { target in
            extractions(of: target.span, in: first.document).flatMap { extraction in
                target.transforms.map { Program(.extract(extraction, $0)) }
            }
        }
        let others = examples.enumerated().dropFirst()
        let explained = unique(candidates + withoutDocument(examples)).filter { program in
            others.allSatisfy { index, example in explains(program, example, at: example.position ?? index) }
        }
        return explained.enumerated()
            .sorted { ($0.element.cost, $0.offset) < ($1.element.cost, $1.offset) }
            .map(\.element)
    }

    private static func explains(_ program: Program, _ example: Example, at position: Int) -> Bool {
        guard let output = program.run(on: example.document, position: position), output.text == example.value
        else { return false }
        guard let selection = example.selection, let span = output.span, span.field == .body else { return true }
        return span.range.overlaps(selection)
    }

    /// Longer numbers are references, not counts.
    private static let highestCount: UInt = 1_000_000_000

    /// Constants and running numbers, which need no document at all.
    private static func withoutDocument(_ examples: [Example]) -> [Program] {
        let values = examples.map(\.value)
        if Set(values).count == 1 { return [Program(.constant(values[0]))] }
        let start = examples[0].position ?? 0, next = examples[1].position ?? 1
        guard let first = Int(values[0]), let second = Int(values[1]), next != start,
            max(first.magnitude, second.magnitude) <= highestCount, (second - first).isMultiple(of: next - start)
        else { return [] }
        let step = (second - first) / (next - start)
        return [Program(.counter(start: first - step * start, step: step))]
    }

    // MARK: Finding the value on the page

    private struct Target {
        let span: Span
        let transforms: [Transform]
    }

    private static func targets(in example: Example) -> [Target] {
        let document = example.document
        let literal = [(Span.Field.body, document.text), (.name, document.name)].flatMap { field, text in
            thinned(occurrences(of: example.value, in: text)).map { Span(field: field, range: $0) }
        }
        let tokens = [(Span.Field.body, document.tokens), (.name, document.nameTokens)].flatMap { field, tokens in
            tokens.filter { [.date, .amount, .number].contains($0.kind) }.map { Span(field: field, range: $0.range) }
        }
        let all = unique(literal + tokens).compactMap { span -> Target? in
            let transforms = Transform.solving(document.string(span), example.value)
            return transforms.isEmpty ? nil : Target(span: span, transforms: transforms)
        }
        guard let selection = example.selection else { return all }
        let selected = all.filter { $0.span.field == .body && $0.span.range.overlaps(selection) }
        return selected.isEmpty ? all : selected
    }

    /// A "1" can be on a page hundreds of times. The ones near the top and the bottom are the likeliest.
    private static func thinned<T>(_ items: [T]) -> [T] {
        items.count <= 2 * mostPerEnd ? items : Array(items.prefix(mostPerEnd) + items.suffix(mostPerEnd))
    }

    private static let mostPerEnd = 12

    /// Whole-word matches, ignoring case.
    private static func occurrences(of value: String, in text: String) -> [Range<String.Index>] {
        guard !value.isEmpty else { return [] }
        var found: [Range<String.Index>] = []
        var start = text.startIndex
        while let match = text.range(of: value, options: .caseInsensitive, range: start..<text.endIndex) {
            if isWholeWord(match, in: text) { found.append(match) }
            start = text.index(after: match.lowerBound)
        }
        return found
    }

    private static func isWholeWord(_ range: Range<String.Index>, in text: String) -> Bool {
        func isWordCharacter(_ character: Character) -> Bool { character.isLetter || character.isNumber }
        let startsInside =
            range.lowerBound > text.startIndex && isWordCharacter(text[range.lowerBound])
            && isWordCharacter(text[text.index(before: range.lowerBound)])
        let endsInside =
            range.upperBound < text.endIndex && isWordCharacter(text[range.upperBound])
            && isWordCharacter(text[text.index(before: range.upperBound)])
        return !startsInside && !endsInside
    }

    // MARK: Describing where it is

    private static let longestLabel = 4
    private static let farthestToken = 5
    private static let separators = [
        ", ", ",", " · ", "·", " | ", "|", ": ", ":", " - ", "-", "_", "/", ".", "@", "#", "(", ")", ";", " ",
    ]

    private static func extractions(of target: Span, in document: SourceDocument) -> [Extraction] {
        locators(for: target, in: document).flatMap { locator -> [Extraction] in
            guard let region = locator.region(in: document), region.contains(target) else { return [] }
            let cuts = locator == .anywhere
                ? tokenCuts(to: target, from: region, in: document) : cuts(to: target, from: region, in: document)
            return cuts.map { Extraction(locator: locator, cuts: $0) }
        }
    }

    private static func locators(for target: Span, in document: SourceDocument) -> [Locator] {
        guard target.field == .body else { return [.fileName] }
        guard let index = document.lines.firstIndex(where: {
            $0.range.lowerBound <= target.range.lowerBound && target.range.upperBound <= $0.range.upperBound
        }) else { return [] }
        let line = document.lines[index]
        return labelsBefore(target, in: line).flatMap { label in
            [true, false].filter { !$0 || line.starts(with: label) }.flatMap { startsLine in
                Occurrence.allCases.map { Locator.after(label: label, startsLine: startsLine, $0) }
            }
        } + neighbours(of: index, in: document.lines)
            + [.line(index), .line(index - document.lines.count), .anywhere]
    }

    /// Runs of words that end somewhere before the target on its own line.
    private static func labelsBefore(_ target: Span, in line: Line) -> [[String]] {
        let before = line.words.prefix { $0.upperBound <= target.range.lowerBound }.count
        guard before > 0 else { return [] }
        return (1...before).reversed().flatMap { end in
            (max(0, end - longestLabel)..<end).map { Array(line.wordTexts[$0..<end]) }
        }
    }

    private static func neighbours(of index: Int, in lines: [Line]) -> [Locator] {
        [1, 2, 3, -1, -2].filter { lines.indices.contains(index - $0) }.flatMap { offset in
            let words = lines[index - offset].wordTexts
            let labels = unique([words.count, 3, 2, 1].map { Array(words.prefix($0)) })
            return labels.flatMap { label in
                Occurrence.allCases.map { Locator.near(label: label, offset: offset, $0) }
            }
        }
    }

    /// Every way to cut `region` down to exactly `target`, in at most two steps.
    private static func cuts(to target: Span, from region: Span, in document: SourceDocument, depth: Int = 2) -> [[Cut]] {
        if region == target { return [[]] }
        guard depth > 0 else { return [] }
        let steps = tokenSteps(around: target, in: region, document) + fieldSteps(around: target, in: region, document)
            + untilSteps(around: target, in: region, document)
        return steps.flatMap { cut, narrowed in
            cuts(to: target, from: narrowed, in: document, depth: depth - 1).map { [cut] + $0 }
        }
    }

    private static func tokenCuts(to target: Span, from region: Span, in document: SourceDocument) -> [[Cut]] {
        tokenSteps(around: target, in: region, document).flatMap { cut, narrowed in
            cuts(to: target, from: narrowed, in: document, depth: 1).map { [cut] + $0 }
        }
    }

    private typealias Step = (cut: Cut, narrowed: Span)

    private static func tokenSteps(around target: Span, in region: Span, _ document: SourceDocument) -> [Step] {
        let tokens = document.tokens(in: region)
        return TokenKind.allCases.flatMap { kind -> [Step] in
            let spans = tokens.filter { $0.kind == kind }.map { Span(field: region.field, range: $0.range) }
            return positions(of: target, in: spans).map { (.token(kind, $0.position), $0.span) }
        }
    }

    private static func fieldSteps(around target: Span, in region: Span, _ document: SourceDocument) -> [Step] {
        separators.flatMap { separator -> [Step] in
            let fields = Cut.fields(of: region, separator: separator, in: document)
            guard fields.count > 1 else { return [] }
            return positions(of: target, in: fields).map { (.field(separator: separator, $0.position), $0.span) }
        }
    }

    private static func untilSteps(around target: Span, in region: Span, _ document: SourceDocument) -> [Step] {
        guard region.field == .body, region.range.lowerBound == target.range.lowerBound else { return [] }
        let next = document.text[target.range.upperBound..<region.range.upperBound].split(whereSeparator: \.isWhitespace)
        guard let word = next.first else { return [] }
        let cut = Cut.until(word: String(word))
        return cut.apply(to: region, in: document).map { [(cut, $0)] }?.filter { $0.narrowed.contains(target) } ?? []
    }

    /// Where the span holding `target` sits, counted from both ends.
    private static func positions(of target: Span, in spans: [Span]) -> [(position: Int, span: Span)] {
        guard let index = spans.firstIndex(where: { $0.contains(target) }) else { return [] }
        return [index, index - spans.count].filter { abs($0) <= farthestToken }.map { ($0, spans[index]) }
    }

    private static func unique<T: Hashable>(_ items: [T]) -> [T] {
        var seen: Set<T> = []
        return items.filter { seen.insert($0).inserted }
    }
}
