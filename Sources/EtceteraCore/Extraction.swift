import Foundation

enum Occurrence: Hashable, Sendable, CaseIterable { case first, last }

/// Where on the page to look.
enum Locator: Hashable, Sendable {
    /// The rest of the line after these words, which may have to be the first on the line.
    case after(label: [String], startsLine: Bool, Occurrence)
    /// The line `offset` lines below (or above) one that starts with these words.
    case near(label: [String], offset: Int, Occurrence)
    /// A line counted from the top, or from the bottom when negative.
    case line(Int)
    case anywhere
    case fileName

    func region(in document: SourceDocument) -> Span? {
        let lines = document.lines
        switch self {
        case .after(let label, let startsLine, let occurrence):
            func valueIndex(_ line: Line) -> Int? {
                let index = startsLine ? (line.starts(with: label) ? label.count : nil) : line.wordIndex(after: label)
                return index.flatMap { line.words.indices.contains($0) ? $0 : nil }
            }
            guard let line = Self.pick(lines, occurrence, where: { valueIndex($0) != nil }),
                let word = valueIndex(lines[line])
            else { return nil }
            return Span(field: .body, range: lines[line].words[word].lowerBound..<lines[line].range.upperBound)
        case .near(let label, let offset, let occurrence):
            guard let line = Self.pick(lines, occurrence, where: { $0.starts(with: label) }),
                lines.indices.contains(line + offset)
            else { return nil }
            return Span(field: .body, range: lines[line + offset].range)
        case .line(let index):
            let line = index < 0 ? lines.count + index : index
            return lines.indices.contains(line) ? Span(field: .body, range: lines[line].range) : nil
        case .anywhere:
            return Span(field: .body, range: document.text.startIndex..<document.text.endIndex)
        case .fileName:
            return Span(field: .name, range: document.name.startIndex..<document.name.endIndex)
        }
    }

    private static func pick(_ lines: [Line], _ occurrence: Occurrence, where matches: (Line) -> Bool) -> Int? {
        switch occurrence {
        case .first: lines.firstIndex(where: matches)
        case .last: lines.lastIndex(where: matches)
        }
    }
}

/// Narrows a region down to part of it. Negative positions count from the end.
enum Cut: Hashable, Sendable {
    case token(TokenKind, Int)
    case field(separator: String, Int)
    case until(word: String)

    func apply(to span: Span, in document: SourceDocument) -> Span? {
        switch self {
        case .token(let kind, let position):
            let ranges = document.tokens(in: span).filter { $0.kind == kind }.map(\.range)
            return Self.element(ranges, at: position).map { Span(field: span.field, range: $0) }
        case .field(let separator, let position):
            let fields = Self.fields(of: span, separator: separator, in: document)
            return Self.element(fields, at: position)
        case .until(let word):
            let text = span.field == .body ? document.text : document.name
            let words = text[span.range].split(whereSeparator: \.isWhitespace)
            guard let stop = words.firstIndex(where: { $0 == word }), stop > 0 else { return nil }
            return Span(field: span.field, range: words[0].startIndex..<words[stop - 1].endIndex)
        }
    }

    /// The pieces between separators, without the spaces around them.
    static func fields(of span: Span, separator: String, in document: SourceDocument) -> [Span] {
        let text = span.field == .body ? document.text : document.name
        return pieces(of: span.range, separator: separator, in: text).compactMap { trimmed($0, in: text) }.map { Span(field: span.field, range: $0) }
    }

    /// Compares bytes rather than characters: the search tries many separators, and this is its inner loop.
    private static func pieces(
        of range: Range<String.Index>, separator: String, in text: String
    ) -> [Range<String.Index>] {
        let bytes = text.utf8, width = separator.utf8.count
        var pieces: [Range<String.Index>] = []
        var start = range.lowerBound, index = range.lowerBound
        while let end = bytes.index(index, offsetBy: width, limitedBy: range.upperBound) {
            if bytes[index] == separator.utf8.first, bytes[index..<end].elementsEqual(separator.utf8) {
                pieces.append(start..<index)
                start = end
                index = end
            } else {
                index = bytes.index(after: index)
            }
        }
        return pieces + [start..<range.upperBound]
    }

    private static func trimmed(_ range: Range<String.Index>, in text: String) -> Range<String.Index>? {
        let piece = text[range]
        guard let first = piece.firstIndex(where: { !$0.isWhitespace }),
            let last = piece.lastIndex(where: { !$0.isWhitespace })
        else { return nil }
        return first..<text.index(after: last)
    }

    private static func element<T>(_ items: [T], at position: Int) -> T? {
        let index = position < 0 ? items.count + position : position
        return items.indices.contains(index) ? items[index] : nil
    }
}

/// A recipe for finding one piece of text in any document of the folder.
struct Extraction: Hashable, Sendable {
    let locator: Locator
    let cuts: [Cut]

    func span(in document: SourceDocument) -> Span? {
        cuts.reduce(locator.region(in: document)) { span, cut in
            span.flatMap { cut.apply(to: $0, in: document) }
        }
    }
}
