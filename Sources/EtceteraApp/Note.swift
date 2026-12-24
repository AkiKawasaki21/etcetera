import EtceteraCore

/// What Etcetera says in its bar.
struct Note: Equatable {
    enum Tone { case quiet, offer, doubt, done }

    struct Key: Equatable {
        let label: String
        let meaning: String
    }

    var tone = Tone.quiet
    var title: String
    var detail: String?
    var keys: [Key] = []
    /// From 0 to 1 while rows are being filled in.
    var progress: Double?
}

extension Note {
    /// The same message for people who listen to it.
    var spoken: String {
        ([title, detail].compactMap(\.self) + keys.map { "\($0.label): \($0.meaning)" })
            .map { $0.last?.isPunctuation == true ? $0 : $0 + "." }
            .joined(separator: " ")
    }

    private static let hold = Key(label: "hold Tab", meaning: "finish the rest")

    static func describing(_ desk: Desk, canRehearse: Bool) -> Note {
        let total = desk.documents.count, filled = desk.ledger.filledRowCount
        if desk.isRunning {
            return Note(tone: .offer, title: "Filling in \(filled) of \(total)", progress: Double(filled) / Double(total))
        }
        if let suggestion = desk.suggestion, let next = suggestion.rows.first {
            return next.needsAttention ? doubt(about: next) : offer(suggestion)
        }
        if desk.filledByEtcetera > 0, filled >= total { return finished(desk, total: total) }
        if filled == 0 {
            return Note(
                title: "Put the first invoice’s client, number, date and total in row 1",
                detail: "Do the second one the same way, and I’ll offer to do the rest.",
                keys: canRehearse ? [Key(label: "⌘D", meaning: "do both for me")] : [])
        }
        return Note(
            title: filled == 1 ? "Finish this row, then do the next invoice the same way" : "Watching",
            detail: "I’ll offer to take over when I see the pattern.")
    }

    private static func offer(_ suggestion: Suggestion) -> Note {
        let count = suggestion.rows.count
        let skipped = suggestion.unlearnedColumns.map { Ledger.columns[$0] }.joined(separator: " or ")
        return Note(
            tone: .offer, title: count == 1 ? "Same again for the last one?" : "Same again for the other \(count)?",
            detail: skipped.isEmpty ? nil : "I couldn’t work out \(skipped), so I’ll leave that empty.",
            keys: [Key(label: "Tab", meaning: "next one")] + (count > 1 ? [hold] : [])
                + [Key(label: "esc", meaning: "not now")])
    }

    private static func doubt(about row: PredictedRow) -> Note {
        let concerns = row.cells.compactMap { cell in
            cell.value.concern.map { describe($0, column: Ledger.columns[cell.address.column], text: cell.value.text) }
        }
        return Note(
            tone: .doubt, title: "\(row.documentID) needs a look", detail: concerns.joined(separator: " "),
            keys: [Key(label: "Tab", meaning: "fill in and mark it"), Key(label: "esc", meaning: "not now")])
    }

    private static func finished(_ desk: Desk, total: Int) -> Note {
        let marked = desk.ledger.origins.values.count { $0 == .etceteraWithDoubts }
        return Note(
            tone: .done, title: "All \(total) invoices are in",
            detail: marked == 0 ? nil : "\(marked) \(marked == 1 ? "row is" : "rows are") marked for you to check.",
            keys: [Key(label: "⌘Z", meaning: "undo")])
    }

    static func describe(_ concern: Concern, column: String, text: String?) -> String {
        switch concern {
        case .missing: "I can’t find \(column) on this one."
        case .ambiguous(let others):
            if let text, let other = others.first { "\(column) could be \(text) or \(other)." }
            else { "I’m not sure about \(column)." }
        case .unfamiliar(.currency(let symbol)): "\(column) is in \(symbol), unlike the others."
        case .unfamiliar(.negative): "\(column) is negative, unlike the others."
        case .unfamiliar(.shape): "\(column) looks different from the others."
        }
    }
}
