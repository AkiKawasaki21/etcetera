import Foundation

/// A document in the folder, read once and indexed for fast lookups.
public struct SourceDocument: Sendable, Identifiable {
    public let name: String
    public let text: String
    let lines: [Line]
    let tokens: [Token]
    let nameTokens: [Token]

    public var id: String { name }

    public init(name: String, text: String) {
        var text = text.replacingOccurrences(of: "\u{00A0}", with: " ")
        text.makeContiguousUTF8()
        self.name = name
        self.text = text
        lines = Line.lines(in: text)
        tokens = TokenScanner.tokens(in: text)
        nameTokens = TokenScanner.tokens(in: name)
    }

    func string(_ span: Span) -> String {
        String(span.field == .body ? text[span.range] : name[span.range])
    }

    func tokens(in span: Span) -> [Token] {
        (span.field == .body ? tokens : nameTokens).filter {
            span.range.lowerBound <= $0.range.lowerBound && $0.range.upperBound <= span.range.upperBound
        }
    }
}

/// A stretch of the document's text, or of its file name.
struct Span: Hashable, Sendable {
    enum Field: Hashable, Sendable { case body, name }

    let field: Field
    let range: Range<String.Index>

    func contains(_ other: Span) -> Bool {
        field == other.field && range.lowerBound <= other.range.lowerBound
            && other.range.upperBound <= range.upperBound
    }
}

/// A line that has something on it, split into words.
struct Line: Hashable, Sendable {
    let range: Range<String.Index>
    let words: [Range<String.Index>]
    let wordTexts: [String]

    static func lines(in text: String) -> [Line] {
        text.split(whereSeparator: \.isNewline).compactMap { line in
            let words = line.split(whereSeparator: \.isWhitespace)
            guard let first = words.first, let last = words.last else { return nil }
            return Line(
                range: first.startIndex..<last.endIndex,
                words: words.map { $0.startIndex..<$0.endIndex },
                wordTexts: words.map(String.init))
        }
    }

    /// The position just after `label`, when the line has it as whole words.
    func wordIndex(after label: [String]) -> Int? {
        guard !label.isEmpty, wordTexts.count >= label.count else { return nil }
        return (0...(wordTexts.count - label.count))
            .first { wordTexts[$0..<($0 + label.count)].elementsEqual(label) }
            .map { $0 + label.count }
    }

    func starts(with label: [String]) -> Bool { wordTexts.starts(with: label) }
}
