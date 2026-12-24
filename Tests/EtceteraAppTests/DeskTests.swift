import EtceteraCore
import Foundation
import Testing
@testable import EtceteraApp

/// The whole demo without windows, on the real sample PDFs.
struct DeskTests {
    private struct Truth: Decodable {
        let file: String
        let client: String
        let number: String
        let issued: String?
        let total: String
        let note: String?

        var cells: [String] { [client, number, issued ?? "", total] }
    }

    private static let samples = URL(filePath: #filePath).deletingLastPathComponent()
        .appending(path: "../../Samples").standardizedFileURL

    private let truth: [Truth]
    private let desk: Desk

    init() async throws {
        truth = try JSONDecoder().decode(
            [Truth].self, from: Data(contentsOf: Self.samples.appending(path: "truth.json")))
        desk = Desk(documents: try await InvoiceFolder.load(Self.samples.appending(path: "Invoices")).documents)
    }

    private func fillInByHand(row: Int) {
        desk.openDocumentID = truth[row].file
        for (column, value) in truth[row].cells.enumerated() {
            desk.write(value, at: CellAddress(row: row, column: column))
        }
    }

    private func cells(in row: Int) -> [String] {
        (0..<4).map { desk.ledger[CellAddress(row: row, column: $0)] }
    }

    @Test func `finishes the folder and stops at the three odd invoices`() async throws {
        fillInByHand(row: 0)
        #expect(desk.suggestion == nil)
        fillInByHand(row: 1)
        #expect(desk.suggestion?.rows.count == 38)

        var stops: [String] = []
        while let next = desk.suggestion?.rows.first {
            if next.needsAttention { stops.append(next.documentID) }
            desk.acceptNext()
        }
        #expect(stops == ["invoice-017.pdf", "invoice-026.pdf", "invoice-034.pdf"])
        #expect(stops == truth.filter { $0.note != nil }.map(\.file))
        for (row, invoice) in truth.enumerated() { #expect(cells(in: row) == invoice.cells) }
    }

    @Test func `holding on stops before an odd invoice, and one undo takes it all back`() async throws {
        fillInByHand(row: 0)
        fillInByHand(row: 1)
        desk.acceptNext()
        let end = await withCheckedContinuation { continuation in
            desk.startRun { continuation.resume(returning: $0) }
        }
        #expect(end == .needsAttention)
        #expect(desk.ledger.filledRowCount == 16)
        #expect(desk.suggestion?.rows.first?.documentID == "invoice-017.pdf")
        #expect(!desk.isRunning)
        desk.undo()
        #expect(desk.ledger.filledRowCount == 2)
        #expect(desk.suggestion?.rows.count == 38)
    }

    @Test func `letting go stops the run`() async {
        fillInByHand(row: 0)
        fillInByHand(row: 1)
        let end = await withCheckedContinuation { continuation in
            desk.startRun { continuation.resume(returning: $0) }
            desk.stopRun()
        }
        #expect(end == .stopped)
        #expect(desk.ledger.filledRowCount < 5)
    }

    @Test func `dismissing hides the offer and undo brings the row back`() {
        fillInByHand(row: 0)
        fillInByHand(row: 1)
        desk.dismissSuggestion()
        #expect(desk.suggestion == nil)
        #expect(desk.acceptNext() == nil)
        desk.undo()
        #expect(cells(in: 1)[3] == "")
    }

    @Test func `marks who filled in each row`() throws {
        fillInByHand(row: 0)
        fillInByHand(row: 1)
        while desk.suggestion?.rows.first.map({ $0.row <= 16 }) == true { desk.acceptNext() }
        #expect(desk.ledger.origins[1] == .person)
        #expect(desk.ledger.origins[2] == .etcetera)
        #expect(desk.ledger.origins[16] == .etceteraWithDoubts)
        desk.write("1018.20", at: CellAddress(row: 16, column: 3))
        #expect(desk.ledger.origins[16] == .person)
        #expect(desk.suggestion?.rows.first?.cells.count == 4)
    }

    @Test func `explains a folder it cannot use`() async throws {
        let empty = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: empty) }
        await #expect(throws: InvoiceFolder.LoadError.self) { try await InvoiceFolder.load(empty) }
        await #expect(throws: InvoiceFolder.LoadError.self) {
            try await InvoiceFolder.load(empty.appending(path: "missing"))
        }
    }
}

struct TabPressTests {
    @Test func `a tap accepts one row`() {
        var press = TabPress()
        #expect(press.down(at: 0, isRepeat: false) == .acceptOne)
        #expect(press.tick(at: 0.1) == nil)
        #expect(press.up() == nil)
        #expect(!press.isDown)
    }

    @Test func `holding runs the rest until release`() {
        var press = TabPress()
        _ = press.down(at: 0, isRepeat: false)
        #expect(press.down(at: 0.2, isRepeat: true) == nil)
        #expect(press.tick(at: 0.4) == .runRest)
        #expect(press.tick(at: 0.5) == nil)
        #expect(press.up() == .stop)
    }

    @Test func `a key that was already held when the offer appeared does nothing`() {
        var press = TabPress()
        #expect(press.down(at: 0, isRepeat: true) == nil)
        #expect(press.tick(at: 1) == nil)
    }
}
