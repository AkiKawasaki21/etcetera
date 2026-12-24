public struct CellAddress: Hashable, Sendable {
    public let row: Int
    public let column: Int

    public init(row: Int, column: Int) {
        self.row = row
        self.column = column
    }
}

public struct PredictedCell: Hashable, Sendable {
    public let address: CellAddress
    public let value: PredictedValue
}

/// One row Etcetera offers to fill in.
public struct PredictedRow: Hashable, Sendable {
    public let documentID: String
    public let row: Int
    public let cells: [PredictedCell]

    public var needsAttention: Bool { cells.contains { $0.value.concern != nil } }
}

/// The rest of the task, as far as Etcetera can see it.
public struct Suggestion: Sendable {
    /// Every row that is left, in the order it will be filled in. Never empty.
    public let rows: [PredictedRow]
    /// Columns the person fills in that no rule explains. These are left alone.
    public let unlearnedColumns: [Int]
    /// The rule for each learned column, in plain words.
    public let rules: [Int: String]

    fileprivate func droppingFirst() -> Suggestion? {
        rows.count > 1
            ? Suggestion(rows: Array(rows.dropFirst()), unlearnedColumns: unlearnedColumns, rules: rules) : nil
    }
}

/// Watches rows being filled in from a folder of documents and works out how to finish.
///
/// A value: every change returns a new session, so undo is keeping the old one.
public struct LoopSession: Sendable {
    private struct Entry {
        let value: String
        let documentID: String?
        let selection: Range<String.Index>?
    }

    /// The person's own rows that show the pattern.
    private struct Pattern {
        let rows: [Int]
        let steps: Steps
    }

    /// Which columns a row has, and how to get from one row to the next.
    private struct Steps {
        let columns: [Int]
        let row: Int
        let document: Int
    }

    public let documents: [SourceDocument]
    public private(set) var suggestion: Suggestion?

    private let indexByID: [String: Int]
    private var entries: [CellAddress: Entry] = [:]
    /// Rows in the order the person started them.
    private var rowOrder: [Int] = []
    private var accepted: [Int: PredictedRow] = [:]
    private var dismissedPattern: [Int]?
    /// The steps behind the latest offer. They still hold when the person does an offered row themselves.
    private var offeredSteps: Steps?
    /// Offered rows the person started on, with what Etcetera expected there.
    private var takenOver: [Int: PredictedRow] = [:]

    public init(documents: [SourceDocument]) {
        self.documents = documents
        indexByID = Dictionary(documents.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// The document a cell is about: what its row says where that is known, what is open otherwise.
    public func document(for address: CellAddress, openDocument: String?) -> String? {
        if let filledIn = accepted[address.row] { return filledIn.documentID }
        // Fixing a cell doesn't make it about another document.
        if let entry = entries[address] { return entry.documentID }
        guard let offered = takenOver[address.row] ?? offer(for: address.row) else { return openDocument }
        // The person may be reading the preview, with an invoice that is already done still open behind it.
        return openDocument.map(isDone) ?? true ? offered.documentID : openDocument
    }

    /// Takes note of a cell the person filled in. An empty value takes the cell back.
    public func recording(
        _ value: String, at address: CellAddress, openDocument: String?, selection: Range<String.Index>? = nil
    ) -> LoopSession {
        var next = self
        let isFilledIn = accepted[address.row] != nil
        let document = document(for: address, openDocument: openDocument)
        let entry = Entry(value: value, documentID: document, selection: document == openDocument ? selection : nil)
        if takenOver[address.row] == nil { next.takenOver[address.row] = offer(for: address.row) }
        next.entries[address] = value.isEmpty ? nil : entry
        if !isFilledIn, !next.rowOrder.contains(address.row) { next.rowOrder.append(address.row) }
        return next.refreshed()
    }

    /// Fills in the next row. Returns nil when there is nothing to accept.
    public func acceptingNext() -> (row: PredictedRow, session: LoopSession)? {
        guard let row = suggestion?.rows.first else { return nil }
        var next = self
        next.accepted[row.row] = row
        // Accepting teaches nothing new, so the other predictions still stand.
        next.suggestion = suggestion?.droppingFirst()
        return (row, next)
    }

    /// Hides the offer until the person fills in another row themselves.
    public func dismissing() -> LoopSession {
        var next = self
        next.dismissedPattern = pattern()?.rows
        next.suggestion = nil
        return next
    }

    private func refreshed() -> LoopSession {
        var next = self
        let pattern = pattern()
        next.suggestion = pattern.flatMap(makeSuggestion)
        if next.suggestion != nil { next.offeredSteps = pattern?.steps }
        return next
    }

    private func offer(for row: Int) -> PredictedRow? { suggestion?.rows.first { $0.row == row } }

    /// Whether a finished row is about this document.
    private func isDone(_ documentID: String) -> Bool {
        accepted.values.contains { $0.documentID == documentID }
            || entries.contains { takenOver[$0.key.row] == nil && $0.value.documentID == documentID }
    }

    // MARK: Spotting the pattern

    private func columns(in row: Int) -> [Int] {
        entries.keys.filter { $0.row == row }.map(\.column).sorted()
    }

    /// The one document a row was filled in from, if there is exactly one.
    private func document(of row: Int) -> Int? {
        let ids = Set(entries.filter { $0.key.row == row }.map(\.value.documentID))
        guard ids.count == 1, let id = ids.first else { return nil }
        return id.flatMap { indexByID[$0] }
    }

    private func pattern() -> Pattern? {
        let rows = rowOrder.filter { document(of: $0) != nil }
        guard let last = rows.last, let previous = rows.dropLast().last,
            let lastDocument = document(of: last), let previousDocument = document(of: previous),
            lastDocument != previousDocument
        else { return nil }
        let steps: Steps
        if let offeredSteps, takenOver[last] != nil || !accepted.isEmpty {
            // The rows in between were filled in by Etcetera, so the last two typed rows say nothing about steps.
            steps = offeredSteps
        } else {
            steps = Steps(
                columns: columns(in: previous), row: last - previous, document: lastDocument - previousDocument)
        }
        guard isComplete(last, steps.columns) else { return nil }
        return Pattern(rows: rows.filter { isComplete($0, steps.columns) }, steps: steps)
    }

    /// A row may leave out what its document doesn't have, and may have remarks in other columns.
    private func isComplete(_ row: Int, _ columns: [Int]) -> Bool {
        let absent = takenOver[row]?.cells.filter { $0.value.text == nil }.map(\.address.column) ?? []
        return Set(self.columns(in: row)).isSuperset(of: Set(columns).subtracting(absent))
    }

    // MARK: Working out the rest

    private func makeSuggestion(from pattern: Pattern) -> Suggestion? {
        guard pattern.rows != dismissedPattern else { return nil }
        let targets = remaining(after: pattern)
        guard !targets.isEmpty else { return nil }
        let learned = Dictionary(
            uniqueKeysWithValues: pattern.steps.columns.compactMap { column in
                learn(column, from: pattern).map { (column, $0) }
            })
        guard learned.values.contains(where: \.readsDocument) else { return nil }
        let rows = targets.map { row, document in
            predict(documents[document], row: row, position: position(of: row, in: pattern), with: learned)
        }
        return Suggestion(
            rows: rows, unlearnedColumns: pattern.steps.columns.filter { learned[$0] == nil },
            rules: learned.mapValues(\.summary))
    }

    /// Corrections count as examples too. A value typed where Etcetera already had doubts may be a one-off,
    /// such as a converted currency, so it is dropped when no rule fits it.
    private func learn(_ column: Int, from pattern: Pattern) -> LearnedColumn? {
        let corrected = accepted.keys.filter { entries[CellAddress(row: $0, column: column)] != nil }.sorted()
        let rows = pattern.rows + corrected
        let undoubted = rows.filter { row in
            let expected = (accepted[row] ?? takenOver[row])?.cells.first { $0.address.column == column }
            return expected?.value.concern == nil
        }
        return LearnedColumn(examples: examples(for: column, rows: rows, in: pattern))
            ?? LearnedColumn(examples: examples(for: column, rows: undoubted, in: pattern))
    }

    private func examples(for column: Int, rows: [Int], in pattern: Pattern) -> [Example] {
        rows.compactMap { row in
            guard let entry = entries[CellAddress(row: row, column: column)],
                let document = entry.documentID.flatMap({ indexByID[$0] })
            else { return nil }
            return Example(
                document: documents[document], value: entry.value, selection: entry.selection,
                position: position(of: row, in: pattern))
        }
    }

    private func position(of row: Int, in pattern: Pattern) -> Int {
        (row - pattern.rows[0]) / pattern.steps.row
    }

    /// The rows and documents that are left, stopping at anything the person already typed.
    private func remaining(after pattern: Pattern) -> [(row: Int, document: Int)] {
        guard let lastRow = pattern.rows.last, let lastDocument = document(of: lastRow) else { return [] }
        let used = accepted.values.map(\.documentID) + entries.values.compactMap(\.documentID)
        let done = Set(used.compactMap { indexByID[$0] })
        var targets: [(row: Int, document: Int)] = []
        var row = lastRow + pattern.steps.row
        var document = lastDocument + pattern.steps.document
        while documents.indices.contains(document), row >= 0 {
            if accepted[row] == nil {
                guard columns(in: row).isEmpty else { break }
                if !done.contains(document) { targets.append((row, document)) }
            }
            row += pattern.steps.row
            document += pattern.steps.document
        }
        return targets
    }

    private func predict(
        _ document: SourceDocument, row: Int, position: Int, with learned: [Int: LearnedColumn]
    ) -> PredictedRow {
        let cells = learned.keys.sorted().compactMap { column in
            learned[column].map {
                PredictedCell(
                    address: CellAddress(row: row, column: column), value: $0.predict(document, position: position))
            }
        }
        return PredictedRow(documentID: document.id, row: row, cells: cells)
    }
}
