import AppKit
import EtceteraCore
import Testing
@testable import EtceteraApp

/// Moving around and typing in the sheet.
struct LedgerGridTests {
    private final class Sheet: LedgerGridDelegate {
        var ledger = Ledger()
        func grid(_ grid: LedgerGridView, didEnter value: String, at address: CellAddress, isPasted: Bool) {
            ledger = ledger.writing(value, at: address)
        }
    }

    private let sheet = Sheet()
    private let window = LedgerWindow(frame: NSRect(x: 0, y: 0, width: 700, height: 600))
    private var grid: LedgerGridView { window.grid }

    init() {
        _ = NSApplication.shared
        window.grid.delegate = sheet
        window.layoutIfNeeded()
    }

    /// Sends a key the way the open cell's text field would.
    private func press(_ command: Selector) throws {
        let field = try #require(grid.subviews.compactMap { $0 as? NSTextField }.first)
        #expect(grid.control(field, textView: NSTextView(), doCommandBy: command))
    }

    @Test func `Return goes back to where the row started`() {
        grid.select(CellAddress(row: 0, column: 0))
        grid.insertTab(nil)
        grid.insertTab(nil)
        #expect(grid.selection == CellAddress(row: 0, column: 2))
        grid.insertBacktab(nil)
        #expect(grid.selection == CellAddress(row: 0, column: 1))
        grid.insertNewline(nil)
        #expect(grid.selection == CellAddress(row: 1, column: 0))
    }

    @Test func `the selection stays on the sheet`() {
        grid.moveUp(nil)
        grid.moveLeft(nil)
        #expect(grid.selection == CellAddress(row: 0, column: 0))
        grid.select(CellAddress(row: 9999, column: 99))
        #expect(grid.selection == CellAddress(row: Ledger.rowCount - 1, column: Ledger.columns.count - 1))
    }

    @Test func `typing starts a cell and Tab keeps it`() throws {
        grid.insertText("Quill")
        #expect(grid.isEditing)
        try press(#selector(NSResponder.insertTab(_:)))
        #expect(!grid.isEditing)
        #expect(sheet.ledger[CellAddress(row: 0, column: 0)] == "Quill")
        #expect(grid.selection == CellAddress(row: 0, column: 1))
    }

    @Test func `Escape leaves the cell as it was`() throws {
        grid.insertText("oops")
        try press(#selector(NSResponder.cancelOperation(_:)))
        #expect(!grid.isEditing)
        #expect(sheet.ledger == Ledger())
    }

    @Test func `copy, paste and delete`() {
        grid.pasteboard = NSPasteboard.withUniqueName()
        grid.insertText("Quill")
        grid.commitEditing()
        grid.copy(nil)
        grid.moveDown(nil)
        grid.paste(nil)
        #expect(sheet.ledger[CellAddress(row: 1, column: 0)] == "Quill")
        grid.deleteBackward(nil)
        #expect(sheet.ledger[CellAddress(row: 1, column: 0)] == "")
        #expect(sheet.ledger.origins[1] == nil)
    }

    @Test func `finds the cell under a point`() {
        let layout = LedgerLayout(width: 700)
        for column in Ledger.columns.indices {
            let address = CellAddress(row: 3, column: column), frame = layout.frame(of: address)
            #expect(layout.address(at: CGPoint(x: frame.midX, y: frame.midY)) == address)
        }
        #expect(layout.address(at: CGPoint(x: 5, y: 5)) == nil)
        #expect(layout.frame(of: CellAddress(row: 0, column: 4)).maxX == 700)
    }

    @Test func `reads out every cell with its place`() throws {
        grid.insertText("Quill")
        grid.commitEditing()
        let cells = try #require(grid.accessibilityChildren() as? [NSAccessibilityElement])
        #expect(cells.count == Ledger.columns.count)
        #expect(cells[0].accessibilityLabel() == "Client, row 1")
        #expect(cells[0].accessibilityValue() as? String == "Quill")
        #expect(cells[0].accessibilityFrameInParentSpace().maxY == grid.bounds.height)
    }

    @Test func `scrolls to keep the next row in view`() {
        window.reveal(row: 60)
        #expect(window.screenFrame(of: CellAddress(row: 60, column: 0)) != nil)
        #expect(window.screenFrame(of: CellAddress(row: 0, column: 0)) == nil)
        window.reveal(row: 0)
        #expect(window.screenFrame(of: CellAddress(row: 0, column: 0)) != nil)
    }
}
