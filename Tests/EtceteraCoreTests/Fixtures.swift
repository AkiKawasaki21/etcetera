@testable import EtceteraCore

/// A small made-up invoice, so tests can vary one thing at a time.
struct InvoiceFixture {
    var file = "invoice-001.pdf"
    var number = "MF-2041"
    var issued: String? = "January 8, 2026"
    var due = "February 7, 2026"
    var client = "Harbor & Vine"
    var address = ["212 Canal Street", "Portland, OR 97209"]
    var items = ["Letterpress cards 200 $2.10 $420.00"]
    var subtotal = "$1,234.50"
    var total = "$1,284.50"

    var document: SourceDocument {
        let lines =
            ["MARLOW & FINCH Invoice", "Print studio", "Invoice no. \(number)"]
            + (issued.map { ["Issued \($0)"] } ?? [])
            + ["Due \(due)", "Bill to", client]
            + address
            + ["Description Qty Rate Amount"]
            + items
            + ["Subtotal \(subtotal)", "Total due \(total)", "Thank you."]
        return SourceDocument(name: file, text: lines.joined(separator: "\n"))
    }
}

enum Folder {
    static let first = InvoiceFixture()
    static let second = InvoiceFixture(
        file: "invoice-002.pdf", number: "MF-2042", issued: "January 14, 2026",
        due: "February 13, 2026", client: "Studio Okafor",
        address: ["9 Fern Row", "Suite 4", "Salem, OR 97301"],
        items: ["Risograph posters 50 $1.40 $70.00", "Binding 2 $8.00 $16.00"],
        subtotal: "$86.00", total: "$92.88")
    static let third = InvoiceFixture(
        file: "invoice-003.pdf", number: "MF-2044", issued: "February 2, 2026",
        due: "March 4, 2026", client: "The Lantern Room", total: "$3,010.00")
    static let fourth = InvoiceFixture(
        file: "invoice-004.pdf", number: "MF-2045", issued: "February 9, 2026",
        due: "March 11, 2026", client: "Quill", total: "$41.00")

    static let ordinary = [first, second, third, fourth].map(\.document)
}
