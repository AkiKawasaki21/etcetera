import Testing
@testable import EtceteraCore

struct SynthesisTests {
    /// Learns from the first two invoices, then predicts the value for `target`.
    private func predict(
        _ values: (String, String), on target: InvoiceFixture = Folder.third
    ) throws -> PredictedValue {
        let examples = [
            Example(document: Folder.first.document, value: values.0),
            Example(document: Folder.second.document, value: values.1),
        ]
        let column = try #require(LearnedColumn(examples: examples))
        return column.predict(target.document, position: 2)
    }

    @Test(arguments: [
        ("Harbor & Vine", "Studio Okafor", "The Lantern Room"),
        ("MF-2041", "MF-2042", "MF-2044"),
        ("2041", "2042", "2044"),
        ("January 8, 2026", "January 14, 2026", "February 2, 2026"),
        ("2026-01-08", "2026-01-14", "2026-02-02"),
        ("$1,284.50", "$92.88", "$3,010.00"),
        ("1284.50", "92.88", "3010.00"),
        ("HARBOR & VINE", "STUDIO OKAFOR", "THE LANTERN ROOM"),
        ("invoice-001", "invoice-002", "invoice-003"),
        ("Unpaid", "Unpaid", "Unpaid"),
        ("1", "2", "3"),
    ])
    func `learns a column from two examples`(first: String, second: String, expected: String) throws {
        let prediction = try predict((first, second))
        #expect(prediction.text == expected)
        #expect(prediction.concern == nil)
    }

    @Test func `finds the city when the address has an extra line`() throws {
        let prediction = try predict(("Portland", "Salem"))
        #expect(prediction.text == "Portland")
    }

    @Test func `points at the text a value came from`() throws {
        let document = Folder.third.document
        let prediction = try predict(("1284.50", "92.88"))
        let source = try #require(prediction.source)
        #expect(document.text[source] == "$3,010.00")
    }

    @Test func `says so when the label is missing`() throws {
        var odd = Folder.third
        odd.issued = nil
        let prediction = try predict(("2026-01-08", "2026-01-14"), on: odd)
        #expect(prediction.text == nil)
        #expect(prediction.concern == .missing)
    }

    @Test func `questions a currency it has not seen`() throws {
        var odd = Folder.third
        odd.total = "€940.00"
        let prediction = try predict(("1284.50", "92.88"), on: odd)
        #expect(prediction.text == "940.00")
        #expect(prediction.concern == .unfamiliar(.currency("€")))
    }

    @Test func `questions a negative amount`() throws {
        var odd = Folder.third
        odd.total = "-$85.00"
        let prediction = try predict(("1284.50", "92.88"), on: odd)
        #expect(prediction.text == "-85.00")
        #expect(prediction.concern == .unfamiliar(.negative))
    }

    @Test func `questions a label that appears twice with different values`() throws {
        var odd = Folder.third
        odd.items.append("Total due $12.00")
        let prediction = try predict(("1284.50", "92.88"), on: odd)
        guard case .ambiguous = prediction.concern else {
            Issue.record("expected an ambiguous reading, got \(String(describing: prediction))")
            return
        }
    }

    /// Learns from one-line documents, which show a single rule at a time.
    private func predict(_ examples: [(line: String, value: String)], on line: String) throws -> PredictedValue {
        let examples = examples.enumerated().map { index, example in
            Example(document: SourceDocument(name: "\(index).txt", text: example.line), value: example.value)
        }
        let column = try #require(LearnedColumn(examples: examples))
        return column.predict(SourceDocument(name: "9.txt", text: line), position: 9)
    }

    @Test func `is not fooled by a name both examples happen to share`() throws {
        let prediction = try predict(
            [("From: Ana Marsh <ana@quill.example>", "quill.example"), ("From: Leo Marsh <leo@fern.example>", "fern.example")],
            on: "From: Mia Holt <mia@oak.example>")
        #expect(prediction.text == "oak.example")
        #expect(prediction.concern == nil)
    }

    @Test(arguments: [
        (["Order: PO 6792", "Order: PO 4536"], "Order: verbal, none issued"),
        (["Grade: C", "Grade: A"], "Grade: INCOMPLETE"),
    ])
    func `questions a value that looks nothing like the examples`(lines: [String], odd: String) throws {
        let examples = lines.map { (line: $0, value: String($0.split(separator: ": ")[1])) }
        #expect(try predict(examples, on: odd).concern == .unfamiliar(.shape))
    }

    /// Every one of these once went in without a word, with the wrong value.
    @Test(arguments: [
        ("$1,284.50", "$92.88", "$85.00-"), ("$1,284.50", "$92.88", "$85.00 CR"), ("$1,284.50", "$92.88", "$1.2M"),
        ("$1,284.50", "$92.88", "(85.00)"), ("234,50 €", "92,88 €", "1 234,50 €"),
        ("₹234.50", "₹92.88", "₹1,23,456.00"), ("€1.284,50", "€92,88", "€12.000"),
    ])
    func `never misreads an unusual amount in silence`(first: String, second: String, odd: String) throws {
        let examples = try [first, second].map { written in
            let style = AmountStyle(keepsSymbol: false, groups: false, fraction: .asWritten)
            return (line: "Total due \(written) incl. VAT", value: try #require(Amount(written)).formatted(style))
        }
        #expect(try predict(examples, on: "Total due \(odd) incl. VAT").concern != nil)
    }

    @Test func `long reference numbers are not a running count`() {
        let examples = ["1000000000000000001", "6000000000000000002"].enumerated().map { index, value in
            Example(document: SourceDocument(name: "\(index).txt", text: "Name"), value: value)
        }
        #expect(LearnedColumn(examples: examples) == nil)
    }

    @Test(arguments: ["-", "_", ".", "a", "#", "1", "$"])
    func `reads a long unbroken run quickly`(character: String) {
        let text = String(repeating: character, count: 20_000)
        let time = ContinuousClock().measure { _ = SourceDocument(name: "x", text: text) }
        #expect(time < .seconds(1))
    }

    @Test func `questions a value cut off inside brackets`() throws {
        let prediction = try predict(
            [("City: Austin, TX", "Austin"), ("City: Salem, OR", "Salem")], on: "City: Remote (moving, 2027)")
        #expect(prediction.concern == .unfamiliar(.shape))
    }

    @Test func `learns nothing from values that are not in the documents`() {
        let examples = [
            Example(document: Folder.first.document, value: "call back"),
            Example(document: Folder.second.document, value: "sent twice"),
        ]
        #expect(LearnedColumn(examples: examples) == nil)
    }

    @Test func `uses the selected text to pick between equal values`() throws {
        // Subtotal and total are the same number in both examples.
        var first = Folder.first, second = Folder.second
        first.subtotal = "$50.00"; first.total = "$50.00"
        second.subtotal = "$92.88"
        let examples = try [(first, "$50.00"), (second, "$92.88")].map { fixture, value in
            let document = fixture.document
            let line = try #require(document.text.range(of: "Subtotal \(value)"))
            let start = document.text.index(line.upperBound, offsetBy: -value.count)
            return Example(document: document, value: value, selection: start..<line.upperBound)
        }
        let column = try #require(LearnedColumn(examples: examples))
        #expect(column.predict(Folder.third.document, position: 2).text == "$1,234.50")
    }

    @Test func `describes what it learned in plain words`() throws {
        let examples = [
            Example(document: Folder.first.document, value: "1284.50"),
            Example(document: Folder.second.document, value: "92.88"),
        ]
        let column = try #require(LearnedColumn(examples: examples))
        #expect(column.summary == "after “Total due”, as a plain number")
    }
}
