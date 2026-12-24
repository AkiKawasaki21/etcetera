import Testing
@testable import EtceteraCore

struct LoopSessionTests {
    private static let columns = [0, 1, 2, 3]

    private static func values(_ fixture: InvoiceFixture) -> [String] {
        switch fixture.file {
        case "invoice-001.pdf": ["Harbor & Vine", "MF-2041", "2026-01-08", "1284.50"]
        case "invoice-002.pdf": ["Studio Okafor", "MF-2042", "2026-01-14", "92.88"]
        default: []
        }
    }

    private static func filling(
        _ session: LoopSession, row: Int, from fixture: InvoiceFixture
    ) -> LoopSession {
        zip(columns, values(fixture)).reduce(session) { session, cell in
            session.recording(
                cell.1, at: CellAddress(row: row, column: cell.0), openDocument: fixture.file)
        }
    }

    private static func afterTwoRows(_ documents: [SourceDocument] = Folder.ordinary) -> LoopSession {
        filling(filling(LoopSession(documents: documents), row: 1, from: Folder.first), row: 2, from: Folder.second)
    }

    @Test func `stays quiet after one row`() {
        let session = Self.filling(LoopSession(documents: Folder.ordinary), row: 1, from: Folder.first)
        #expect(session.suggestion == nil)
    }

    @Test func `offers the rest as soon as the second row is complete`() throws {
        let suggestion = try #require(Self.afterTwoRows().suggestion)
        #expect(suggestion.rows.map(\.documentID) == ["invoice-003.pdf", "invoice-004.pdf"])
        #expect(suggestion.rows.map(\.row) == [3, 4])
        #expect(suggestion.rows[0].cells.map(\.value.text) == ["The Lantern Room", "MF-2044", "2026-02-02", "3010.00"])
        #expect(suggestion.rows.allSatisfy { !$0.needsAttention })
    }

    @Test func `accepting moves on to the next row`() throws {
        let (row, session) = try #require(Self.afterTwoRows().acceptingNext())
        #expect(row.documentID == "invoice-003.pdf")
        #expect(session.suggestion?.rows.map(\.documentID) == ["invoice-004.pdf"])
        let (_, finished) = try #require(session.acceptingNext())
        #expect(finished.suggestion == nil)
    }

    @Test func `dismissing hides the offer until another row is done by hand`() {
        let dismissed = Self.afterTwoRows().dismissing()
        #expect(dismissed.suggestion == nil)
        let third = ["The Lantern Room", "MF-2044", "2026-02-02", "3010.00"]
        let resumed = zip(Self.columns, third).reduce(dismissed) { session, cell in
            session.recording(cell.1, at: CellAddress(row: 3, column: cell.0), openDocument: "invoice-003.pdf")
        }
        #expect(resumed.suggestion?.rows.map(\.documentID) == ["invoice-004.pdf"])
    }

    @Test func `follows the person when they work backwards through the folder`() throws {
        let session = Self.filling(
            Self.filling(LoopSession(documents: Folder.ordinary.reversed()), row: 5, from: Folder.first),
            row: 6, from: Folder.second)
        // Reversed folder: 002 comes before 001, so the next one would be before 002.
        #expect(session.suggestion?.rows.map(\.documentID) == ["invoice-003.pdf", "invoice-004.pdf"])
        #expect(session.suggestion?.rows.map(\.row) == [7, 8])
    }

    @Test func `ignores two rows about the same document`() {
        let session = Self.filling(
            Self.filling(LoopSession(documents: Folder.ordinary), row: 1, from: Folder.first), row: 2, from: Folder.first)
        #expect(session.suggestion == nil)
    }

    @Test func `never offers to write over something the person typed`() throws {
        let session = LoopSession(documents: Folder.ordinary)
            .recording("keep me", at: CellAddress(row: 4, column: 0), openDocument: nil)
        let filled = Self.filling(Self.filling(session, row: 1, from: Folder.first), row: 2, from: Folder.second)
        #expect(filled.suggestion?.rows.map(\.row) == [3])
    }

    @Test func `a correction teaches it`() throws {
        // Both examples fit "first line under Bill to" and "Issued"; the correction asks for the due date.
        let (_, accepted) = try #require(Self.afterTwoRows().acceptingNext())
        let corrected = accepted.recording(
            "Quill (new)", at: CellAddress(row: 3, column: 0), openDocument: "invoice-001.pdf")
        // Nothing explains that value, so the column is left for the person and the rest still works.
        let next = try #require(corrected.suggestion?.rows.first)
        #expect(next.cells.map(\.address.column) == [1, 2, 3])
        #expect(corrected.suggestion?.unlearnedColumns == [0])
    }

    @Test func `fixing a cell it had doubts about does not spoil the column`() throws {
        var odd = Folder.third
        odd.total = "€940.00"
        let session = Self.afterTwoRows([Folder.first, Folder.second, odd, Folder.fourth].map(\.document))
        let (_, accepted) = try #require(session.acceptingNext())
        let corrected = accepted.recording("1018.20", at: CellAddress(row: 3, column: 3), openDocument: nil)
        #expect(corrected.suggestion?.unlearnedColumns == [])
        #expect(corrected.suggestion?.rows.first?.cells.last?.value.text == "41.00")
    }

    @Test func `carries on after the person does an offered row themselves`() throws {
        let copies = (5...8).map { SourceDocument(name: "invoice-00\($0).pdf", text: Folder.first.document.text) }
        let (_, accepted) = try #require(Self.afterTwoRows(Folder.ordinary + copies).acceptingNext())
        // Invoice 003 is still open behind the preview of 004.
        #expect(accepted.document(for: CellAddress(row: 4, column: 0), openDocument: "invoice-003.pdf") == "invoice-004.pdf")
        let quill = ["Quill", "MF-2045", "2026-02-09", "41.00"]
        let typed = zip(Self.columns, quill).reduce(accepted) { session, cell in
            session.recording(cell.1, at: CellAddress(row: 4, column: cell.0), openDocument: "invoice-003.pdf")
        }
        #expect(typed.suggestion?.rows.map(\.row) == [5, 6, 7, 8])
        #expect(typed.suggestion?.rows.first?.documentID == "invoice-005.pdf")

        // The same after saying "not now" first and opening the invoice.
        let dismissed = zip(Self.columns, quill).reduce(accepted.dismissing()) { session, cell in
            session.recording(cell.1, at: CellAddress(row: 4, column: cell.0), openDocument: "invoice-004.pdf")
        }
        #expect(dismissed.suggestion?.rows.map(\.row) == [5, 6, 7, 8])
    }

    @Test func `carries on when the person leaves out what an invoice does not have`() throws {
        var odd = Folder.third
        odd.issued = nil
        let session = Self.afterTwoRows([Folder.first, Folder.second, odd, Folder.fourth].map(\.document))
        let typed = [(0, "The Lantern Room"), (1, "MF-2044"), (3, "3010.00")].reduce(session) { session, cell in
            session.recording(cell.1, at: CellAddress(row: 3, column: cell.0), openDocument: "invoice-003.pdf")
        }
        let next = try #require(typed.suggestion?.rows.first)
        #expect(next.cells.map(\.value.text) == ["Quill", "MF-2045", "2026-02-09", "41.00"])
    }

    @Test func `a remark in a spare column does not end the offer`() {
        let session = Self.afterTwoRows().recording(
            "paid late", at: CellAddress(row: 2, column: 4), openDocument: "invoice-002.pdf")
        #expect(session.suggestion?.rows.count == 2)
        #expect(session.suggestion?.unlearnedColumns == [])
    }

    @Test func `fixing a typo in an earlier row keeps it about its own invoice`() {
        let typo = Self.afterTwoRows().recording(
            "Harbour & Vine", at: CellAddress(row: 1, column: 0), openDocument: "invoice-002.pdf")
        let fixed = typo.recording(
            "Harbor & Vine", at: CellAddress(row: 1, column: 0), openDocument: "invoice-002.pdf")
        #expect(fixed.suggestion?.rows.count == 2)
        #expect(fixed.suggestion?.unlearnedColumns == [])
    }

    @Test func `does not offer a document that is already in the sheet`() {
        let started = LoopSession(documents: Folder.ordinary).recording(
            "Quill", at: CellAddress(row: 10, column: 0), openDocument: "invoice-004.pdf")
        let session = Self.filling(Self.filling(started, row: 1, from: Folder.first), row: 2, from: Folder.second)
        #expect(session.suggestion?.rows.map(\.documentID) == ["invoice-003.pdf"])
    }

    @Test func `clearing a cell takes the example back`() {
        let session = Self.afterTwoRows().recording(
            "", at: CellAddress(row: 2, column: 3), openDocument: "invoice-002.pdf")
        #expect(session.suggestion == nil)
    }

    @Test func `flags only the row that needs a look`() throws {
        var odd = Folder.third
        odd.total = "€940.00"
        let session = Self.afterTwoRows([Folder.first, Folder.second, odd, Folder.fourth].map(\.document))
        #expect(session.suggestion?.rows.map(\.needsAttention) == [true, false])
    }
}
