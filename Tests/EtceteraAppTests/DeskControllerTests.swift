import AppKit
import EtceteraCore
import PDFKit
import Testing
@testable import EtceteraApp

/// The windows and the keyboard, driven by events but never shown.
struct DeskControllerTests {
    private static let samples = URL(filePath: #filePath).deletingLastPathComponent()
        .appending(path: "../../Samples/Invoices").standardizedFileURL
    private static let tab: UInt16 = 48, escape: UInt16 = 53

    private let controller: DeskController
    private var desk: Desk { controller.desk }
    private var grid: LedgerGridView { controller.ledgerWindow.grid }

    init() async throws {
        _ = NSApplication.shared
        let screen = NSRect(x: 0, y: 0, width: 1470, height: 890)
        controller = DeskController(folder: try await InvoiceFolder.load(Self.samples), screen: screen)
        controller.overlay.place(in: screen)
        controller.ledgerWindow.layoutIfNeeded()
        controller.invoicesWindow.layoutIfNeeded()
    }

    /// `after` is how long after now the key is pressed.
    private func key(
        _ code: UInt16, _ type: NSEvent.EventType = .keyDown, after delay: TimeInterval = 1, isRepeat: Bool = false
    ) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime + delay,
                windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: isRepeat,
                keyCode: code))
    }

    private func fillInTwoRows() {
        for invoice in Rehearsal.sample {
            controller.desk.openDocumentID = invoice.file
            for step in invoice.steps { controller.desk.write(step.written, at: step.address) }
        }
    }

    @Test func `Tab belongs to the spreadsheet until there is an offer`() throws {
        #expect(try !controller.handle(key(Self.tab)))
        fillInTwoRows()
        #expect(try controller.handle(key(Self.tab)))
        #expect(desk.ledger.filledRowCount == 3)
    }

    @Test func `a Tab meant for the spreadsheet does not accept a brand new offer`() throws {
        fillInTwoRows()
        #expect(try controller.handle(key(Self.tab, after: 0.05)))
        #expect(desk.ledger.filledRowCount == 2)
    }

    @Test func `repeats of a held Tab never reach the spreadsheet`() throws {
        fillInTwoRows()
        _ = try controller.handle(key(Self.tab))
        #expect(try controller.handle(key(Self.tab, isRepeat: true)))
        #expect(desk.ledger.filledRowCount == 3)
        _ = try controller.handle(key(Self.tab, .keyUp))
    }

    @Test func `Escape puts the offer away`() throws {
        fillInTwoRows()
        #expect(try controller.handle(key(Self.escape)))
        #expect(desk.suggestion == nil)
        #expect(try !controller.handle(key(Self.tab)))
    }

    @Test func `undo goes back to the invoice that was open and does not replay the explanation`() throws {
        fillInTwoRows()
        let flight = controller.overlay.stage.flight
        _ = try controller.handle(key(Self.tab))
        #expect(controller.invoicesWindow.openFile?.source.id == "invoice-003.pdf")
        controller.undo()
        #expect(controller.invoicesWindow.openFile?.source.id == "invoice-002.pdf")
        #expect(controller.overlay.stage.flight == flight)
    }

    @Test func `the sheet is as wide as its window and stays put sideways`() {
        #expect(grid.frame.width == controller.ledgerWindow.scrolledContent.bounds.width)
        grid.select(CellAddress(row: 1, column: Ledger.columns.count - 1))
        #expect(controller.ledgerWindow.scrolledContent.bounds.minX == 0)
    }

    @Test func `a paste remembers which of two equal amounts was selected`() throws {
        // Invoice 001 has the same subtotal and total. Only the selection says which one was meant.
        let file = try #require(controller.invoicesWindow.openFile)
        let line = try #require(file.source.text.range(of: "Subtotal $333.00"))
        let start = file.source.text.index(line.upperBound, offsetBy: -"$333.00".count)
        let place = try #require(file.location(of: start..<line.upperBound))
        let page = try #require(controller.invoicesWindow.pageView.document?.page(at: place.page))
        controller.invoicesWindow.pageView.setCurrentSelection(page.selection(for: place.range), animate: false)

        let selected = try #require(controller.invoicesWindow.selectedText())
        #expect(selected.text == "$333.00")
        #expect(selected.range == start..<line.upperBound)

        grid.pasteboard = NSPasteboard.withUniqueName()
        grid.pasteboard.setString("$333.00\n", forType: .string)
        grid.paste(nil)
        #expect(desk.ledger[CellAddress(row: 0, column: 0)] == "$333.00")
    }

    @Test func `the preview marks each value on the page`() throws {
        fillInTwoRows()
        let scene = controller.makeScene()
        let page = try #require(scene.peek?.frame)
        #expect(scene.cells.count == 4)
        for cell in scene.cells { #expect(page.contains(try #require(cell.source))) }
        #expect(scene.note.title == "Same again for the other 38?")
    }

    @Test func `a cell still being typed belongs to the invoice that was open`() {
        grid.select(CellAddress(row: 0, column: 0))
        grid.insertText("Harbor & Vine")
        #expect(grid.isEditing)
        controller.invoicesWindow.pick("invoice-002.pdf")
        #expect(!grid.isEditing)
        #expect(desk.ledger[CellAddress(row: 0, column: 0)] == "Harbor & Vine")
        #expect(desk.openDocumentID == "invoice-002.pdf")
        #expect(controller.invoicesWindow.openFile?.source.id == "invoice-002.pdf")
    }

    @Test func `starting over drops half-typed text`() {
        grid.insertText("half typed")
        controller.startOver()
        #expect(desk.ledger == Ledger())
        #expect(!grid.isEditing)
    }

    @Test func `doing a flagged row by hand opens its invoice and keeps the offer`() throws {
        fillInTwoRows()
        while desk.suggestion?.rows.first?.needsAttention == false { controller.desk.acceptNext() }
        for (column, value) in ["Atelier Verbeek", "MF-2061", "2026-05-31", "1018.20"].enumerated() {
            controller.desk.write(value, at: CellAddress(row: 16, column: column))
        }
        #expect(controller.invoicesWindow.openFile?.source.id == "invoice-017.pdf")
        #expect(desk.suggestion?.rows.first?.documentID == "invoice-018.pdf")
        #expect(desk.suggestion?.rows.count == 23)
        #expect(desk.suggestion?.unlearnedColumns == [])
    }

    @Test func `closing the invoices takes the preview away`() {
        fillInTwoRows()
        controller.invoicesWindow.close()
        #expect(controller.makeScene().peek == nil)
        #expect(controller.makeScene().cells.count == 4)
    }

    @Test func `starting over clears the desk`() {
        fillInTwoRows()
        controller.startOver()
        #expect(desk.ledger == Ledger())
        #expect(desk.suggestion == nil)
        #expect(controller.canRehearse || SampleFolder.url == nil)
    }
}
