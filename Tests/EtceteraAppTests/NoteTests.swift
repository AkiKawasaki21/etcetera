import EtceteraCore
import Foundation
import Testing
@testable import EtceteraApp

/// What Etcetera says at each point of the demo.
struct NoteTests {
    private let desk: Desk

    init() async throws {
        let samples = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Samples/Invoices")
        desk = Desk(documents: try await InvoiceFolder.load(samples.standardizedFileURL).documents)
    }

    private var note: Note { Note.describing(desk, canRehearse: false) }

    private func fillIn(_ invoice: Rehearsal.Invoice) {
        desk.openDocumentID = invoice.file
        for step in invoice.steps { desk.write(step.written, at: step.address) }
    }

    private func acceptUntilDoubt() {
        while desk.suggestion?.rows.first?.needsAttention == false { desk.acceptNext() }
    }

    @Test func `starts by saying what to do`() {
        #expect(note.keys.isEmpty)
        #expect(Note.describing(desk, canRehearse: true).keys.map(\.label) == ["⌘D"])
        fillIn(Rehearsal.sample[0])
        #expect(note.title == "Finish this row, then do the next invoice the same way")
    }

    @Test func `walks through the whole folder`() {
        Rehearsal.sample.forEach(fillIn)
        #expect(note.tone == .offer)
        #expect(note.spoken == "Same again for the other 38? Tab: next one. hold Tab: finish the rest. esc: not now.")

        acceptUntilDoubt()
        #expect(note.tone == .doubt)
        #expect(note.title == "invoice-017.pdf needs a look")
        #expect(note.detail == "Total is in €, unlike the others.")
        desk.acceptNext()
        acceptUntilDoubt()
        #expect(note.detail == "I can’t find Issued on this one.")
        desk.acceptNext()
        acceptUntilDoubt()
        #expect(note.detail == "Total is negative, unlike the others.")

        while desk.suggestion?.rows.count ?? 0 > 1 { desk.acceptNext() }
        #expect(note.title == "Same again for the last one?")
        #expect(!note.keys.contains { $0.label == "hold Tab" })
        desk.acceptNext()
        #expect(note.tone == .done)
        #expect(note.detail == "3 rows are marked for you to check.")
    }

    @Test func `owns up to a column it could not learn`() {
        for (row, invoice) in Rehearsal.sample.enumerated() {
            fillIn(invoice)
            desk.write(["call back", "sent twice"][row], at: CellAddress(row: row, column: 4))
        }
        #expect(note.detail == "I couldn’t work out Notes, so I’ll leave that empty.")
    }

    @Test(arguments: [
        (Concern.ambiguous(["12.00"]), "Total could be 10.00 or 12.00."), (.ambiguous([]), "I’m not sure about Total."),
        (.unfamiliar(.shape), "Total looks different from the others."),
    ])
    func `explains a doubt in plain words`(concern: Concern, expected: String) {
        #expect(Note.describe(concern, column: "Total", text: "10.00") == expected)
    }
}
