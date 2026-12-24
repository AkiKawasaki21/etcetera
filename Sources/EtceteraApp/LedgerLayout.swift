import AppKit
import EtceteraCore

/// Where cells are in the grid.
struct LedgerLayout {
    static let rowHeight: CGFloat = 26
    static let headerHeight: CGFloat = 28
    static let gutter: CGFloat = 44
    static let padding: CGFloat = 9
    private static let widths: [CGFloat] = [208, 98, 108, 100, 120]

    private static let scrollerWidth: CGFloat = 17
    static let windowWidth = gutter + widths.reduce(0, +) + scrollerWidth

    /// The last column takes whatever width is left.
    let width: CGFloat

    func xRange(of column: Int) -> ClosedRange<CGFloat> {
        let start = Self.gutter + Self.widths.prefix(column).reduce(0, +)
        let isLast = column == Self.widths.count - 1
        return start...(isLast ? max(width, start) : start + Self.widths[column])
    }

    func frame(of address: CellAddress) -> CGRect {
        let columns = xRange(of: address.column)
        return CGRect(
            x: columns.lowerBound, y: CGFloat(address.row) * Self.rowHeight,
            width: columns.upperBound - columns.lowerBound, height: Self.rowHeight)
    }

    func address(at point: CGPoint) -> CellAddress? {
        let row = Int(point.y / Self.rowHeight)
        guard point.x >= Self.gutter, (0..<Ledger.rowCount).contains(row),
            let column = Ledger.columns.indices.last(where: { xRange(of: $0).lowerBound <= point.x })
        else { return nil }
        return CellAddress(row: row, column: column)
    }

    /// Numbers line up on the right.
    static func isNumeric(_ value: String) -> Bool {
        value.contains(where: \.isNumber) && value.allSatisfy { $0.isNumber || ".,-$€£ ".contains($0) }
    }
}
