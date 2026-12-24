import EtceteraCore

/// The spreadsheet's contents. A value, so undo is keeping the old one.
struct Ledger: Equatable {
    enum Origin { case person, etcetera, etceteraWithDoubts }

    static let columns = ["Client", "Invoice", "Issued", "Total", "Notes"]
    static let rowCount = 200

    private(set) var values: [CellAddress: String] = [:]
    /// Who filled in each row.
    private(set) var origins: [Int: Origin] = [:]

    subscript(address: CellAddress) -> String { values[address] ?? "" }

    var filledRowCount: Int { Set(values.keys.map(\.row)).count }

    func writing(_ value: String, at address: CellAddress) -> Ledger {
        var next = self
        next.values[address] = value.isEmpty ? nil : value
        let isEmptyRow = !next.values.keys.contains { $0.row == address.row }
        // Going over a doubtful row by hand settles it.
        next.origins[address.row] = isEmptyRow ? nil : (origins[address.row] == .etcetera ? .etcetera : .person)
        return next
    }

    func filling(_ row: PredictedRow) -> Ledger {
        var next = self
        for cell in row.cells { next.values[cell.address] = cell.value.text }
        next.origins[row.row] = row.needsAttention ? .etceteraWithDoubts : .etcetera
        return next
    }
}
