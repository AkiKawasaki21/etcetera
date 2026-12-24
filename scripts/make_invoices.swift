// Generates 40 sample invoices for the demo, plus Samples/truth.json.
// Run from the project root: swift scripts/make_invoices.swift
// The data is seeded, so every run produces the same invoices.

import AppKit
import CoreText
import Foundation

// MARK: - Seeded randomness

struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: - Model (money is always whole cents)

struct Client {
    let name: String
    let street: String
    let suite: String?
    let city: String
}

struct Item {
    let text: String
    let quantity: Int
    let rate: Int
    var amount: Int { quantity * rate }
}

struct Invoice {
    let index: Int
    let title: String
    let number: String
    let issued: Date?
    let due: Date
    let po: String?
    let client: Client
    let items: [Item]
    let discount: Int
    let tax: Int
    let currency: String
    let closing: String
    let note: String?

    var subtotal: Int { items.reduce(0) { $0 + $1.amount } }
    var total: Int { subtotal - discount + tax }
    var file: String { String(format: "invoice-%03d.pdf", index) }
}

// MARK: - Fictional clients: name|street|suite|city

let clientRows = """
Harbor & Vine|212 Saltmarsh Road||Astoria, OR 97103
Studio Okafor|47 Kiln Street|Suite 3B|Portland, OR 97214
The Lantern Room|9 Candlewick Court||Eugene, OR 97401
Quillon|1180 Morrow Avenue||Seattle, WA 98103
Bramble Street Bakery|64 Bramble Street||Bend, OR 97701
Fernwick|305 Understory Way|Unit 12|Olympia, WA 98501
Pell & Ashgrove Architects|82 Drafting Row|Suite 400|Tacoma, WA 98402
Marigold Yoga Collective|17 Stillwater Lane||Ashland, OR 97520
The Greater Halvorsen Valley Arts and Letters Society|5 Almanac Square||Salem, OR 97301
Cobalt Kettle|741 Foundry Street||Spokane, WA 99201
Juniper Fold Books|23 Margin Alley||Corvallis, OR 97330
Northlight Ceramics|390 Glaze Road|Studio 7|Hood River, OR 97031
Osprey & Oar|14 Tidewater Drive||Newport, OR 97365
Velanne|58 Orchard Spur||Boise, ID 83702
Tindle Toy Workshop|126 Marble Run||Vancouver, WA 98660
Red Clover Farm Stand|2045 Furrow Road||McMinnville, OR 97128
Atelier Verbeek|Lindewater 14||9000 Ghent, Belgium
Saffron Table|33 Peppercorn Lane||Portland, OR 97209
Mosswood Veterinary Clinic|470 Bracken Avenue|Suite 110|Bellingham, WA 98225
Halcyon Cycle Works|88 Spoke Street||Missoula, MT 59801
Dovetail|6 Joinery Court||Sisters, OR 97759
Wrenfield Chamber Orchestra|215 Cadence Boulevard|Suite 2|Eugene, OR 97403
Larkspur & Daughters Florist|71 Petal Row||Bend, OR 97702
Ironwood Climbing Gym|904 Belay Way||Reno, NV 89501
Copperline Coffee Roasters|19 First Crack Road||Portland, OR 97202
Ostrander|52 Ledger Lane|Floor 2|Sacramento, CA 95814
Paper Moon Puppet Theatre|300 Proscenium Street||Ashland, OR 97520
Cinder & Salt|11 Ember Walk||Walla Walla, WA 99362
The Quiet Hours Sleep Clinic|640 Drowsy Hollow Road|Suite 9|Medford, OR 97501
Nettle Botanicals|27 Tincture Close||Arcata, CA 95521
Brightwater Swim School|1502 Lane Five Drive||Kennewick, WA 99336
Foxglove Letterbox|4 Envoy Street||Astoria, OR 97103
Magpie Vintage|133 Trinket Avenue|Unit B|Tacoma, WA 98405
Summit Fern Outfitters|860 Switchback Road||Leavenworth, WA 98826
Kestrel Law Partners|45 Brief Street|Suite 1200|Portland, OR 97204
Plum|78 Damson Way||Eureka, CA 95501
Aldous Green Landscape Design|219 Trellis Path||Gresham, OR 97030
The Barnacle Supper Club|3 Mooring Lane||Cannon Beach, OR 97110
Wildgrain Pizzeria|502 Proofing Street||Yakima, WA 98901
Little Comet Preschool|96 Orbit Circle||Beaverton, OR 97005
"""

func parseClients(_ rows: String) -> [Client] {
    rows.split(separator: "\n").map { row in
        let parts = row.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        let suite = parts[2].isEmpty ? nil : parts[2]
        return Client(name: parts[0], street: parts[1], suite: suite, city: parts[3])
    }
}

// MARK: - Catalogue: description, rate in cents, quantity choices

let catalogue: [(text: String, rate: Int, quantities: [Int])] = [
    ("Letterpress business cards", 85, [100, 250, 500]),
    ("Letterpress invitation suite", 420, [50, 75, 120]),
    ("Risograph posters, A2, two colour", 340, [25, 50, 100]),
    ("Risograph zines, 24 pages", 560, [40, 60, 150]),
    ("Saddle stitch binding", 110, [50, 100, 200]),
    ("Perfect bound catalogues", 975, [20, 40, 80]),
    ("Cotton paper stock, 600 gsm", 4800, [1, 2, 4]),
    ("Hand-sewn notebooks", 1150, [12, 24, 48]),
    ("Screen printed tote bags", 925, [30, 50, 90]),
    ("Die-cut swing tags", 38, [200, 500, 1000]),
    ("Foil stamped certificates", 395, [20, 35, 60]),
    ("Envelope printing, C6", 62, [100, 250, 300]),
    ("Menu cards, duplex", 145, [40, 80, 160]),
    ("Design and layout, hourly", 7500, [1, 2, 3, 5]),
    ("Plate making", 3500, [1, 2, 3]),
]

let smallJobs: [Item] = [
    Item(text: "Press proof, single sheet", quantity: 2, rate: 1800),
    Item(text: "Reprint of swing tags", quantity: 100, rate: 38),
    Item(text: "Paper sample pack", quantity: 1, rate: 2400),
]

let closings = [
    "Thank you for printing with us.",
    "Payment by bank transfer or cheque is welcome.",
    "Set by hand, with thanks.",
    "Please quote the invoice number with your payment.",
    "We look forward to the next run.",
]

// MARK: - Invoice plan

let specialNotes = [
    17: "Billed in euros",
    26: "No issue date",
    34: "Credit note with a negative total",
]
let itemCounts = [
    3, 5, 2, 4, 6, 1, 3, 7, 4, 1, 5, 2, 6, 3, 7, 4, 2, 5, 3, 6,
    4, 1, 7, 2, 5, 3, 4, 6, 2, 7, 3, 5, 4, 1, 6, 2, 7, 3, 5, 4,
]
let purchaseOrderFiles: Set = [2, 5, 8, 13, 15, 19, 23, 28, 30, 33, 37, 39, 40]
let discountFiles: Set = [4, 8, 15, 21, 23, 29, 35, 37]
let taxFiles: Set = [2, 5, 8, 12, 15, 18, 23, 27, 30, 33, 37, 39]
let smallJobFiles = [10: 0, 22: 1, 6: 2]
let numberGaps: Set = [7, 12, 20, 29]

let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

func day(_ offset: Int) -> Date {
    let start = calendar.date(from: DateComponents(year: 2026, month: 1, day: 8))!
    return calendar.date(byAdding: .day, value: offset, to: start)!
}

func randomItems(count: Int, using rng: inout SplitMix64) -> [Item] {
    catalogue.shuffled(using: &rng).prefix(count).map { entry in
        let quantity = entry.quantities.randomElement(using: &rng)!
        return Item(text: entry.text, quantity: quantity, rate: entry.rate)
    }
}

func items(for index: Int, using rng: inout SplitMix64) -> [Item] {
    if index == 34 {
        return [Item(text: "Credit for misprinted menu cards", quantity: 1, rate: -8500)]
    }
    if index == 17 {
        return [
            Item(text: "Letterpress invitation suite", quantity: 120, rate: 450),
            Item(text: "Envelope printing, C6", quantity: 250, rate: 80),
            Item(text: "Design and layout, hourly", quantity: 2, rate: 10000),
        ]
    }
    if let job = smallJobFiles[index] { return [smallJobs[job]] }
    return randomItems(count: itemCounts[index - 1], using: &rng)
}

func percent(_ rate: Int, of cents: Int) -> Int { (cents * rate + 50) / 100 }

func closingLine(for index: Int) -> String {
    if index == 34 { return "This credit will be applied to your next invoice." }
    return closings[(index - 1) % closings.count]
}

func makeInvoice(_ index: Int, client: Client, serial: Int, using rng: inout SplitMix64) -> Invoice {
    let lines = items(for: index, using: &rng)
    let subtotal = lines.reduce(0) { $0 + $1.amount }
    let discount = discountFiles.contains(index) ? percent(10, of: subtotal) : 0
    let tax = taxFiles.contains(index) ? percent(8, of: subtotal - discount) : 0
    let issued = day((index - 1) * 88 / 10 + Int.random(in: 0...3, using: &rng))
    return Invoice(
        index: index,
        title: index == 34 ? "Credit note" : "Invoice",
        number: index == 34 ? "CN-0034" : "MF-\(serial)",
        issued: index == 26 ? nil : issued,
        due: calendar.date(byAdding: .day, value: 30, to: issued)!,
        po: purchaseOrderFiles.contains(index) ? "PO-\(7700 + index * 17)" : nil,
        client: client, items: lines, discount: discount, tax: tax,
        currency: index == 17 ? "EUR" : "USD",
        closing: closingLine(for: index),
        note: specialNotes[index])
}

func makeInvoices() -> [Invoice] {
    var rng = SplitMix64(seed: 2026)
    var serial = 2040
    return parseClients(clientRows).enumerated().map { offset, client in
        let index = offset + 1
        serial += numberGaps.contains(index) ? 3 : 1
        return makeInvoice(index, client: client, serial: serial, using: &rng)
    }
}

// MARK: - Formatting

func decimal(_ cents: Int, grouped: Bool) -> String {
    let magnitude = abs(cents)
    var whole = String(magnitude / 100)
    if grouped && magnitude >= 100_000 {
        whole.insert(",", at: whole.index(whole.endIndex, offsetBy: -3))
    }
    return (cents < 0 ? "-" : "") + whole + String(format: ".%02d", magnitude % 100)
}

func money(_ cents: Int, _ currency: String) -> String {
    let symbol = currency == "EUR" ? "€" : "$"
    let digits = decimal(abs(cents), grouped: true)
    return (cents < 0 ? "-" : "") + symbol + digits
}

func formatted(_ date: Date, _ pattern: String) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = calendar.timeZone
    formatter.dateFormat = pattern
    return formatter.string(from: date)
}

// MARK: - Drawing

let page = CGRect(x: 0, y: 0, width: 420, height: 595)
let left: CGFloat = 40
let right: CGFloat = 380
let quantityEdge: CGFloat = 253
let rateEdge: CGFloat = 310

let ink = NSColor(srgbRed: 0.13, green: 0.12, blue: 0.11, alpha: 1)
let soft = NSColor(srgbRed: 0.42, green: 0.40, blue: 0.38, alpha: 1)
let accent = NSColor(srgbRed: 0.56, green: 0.20, blue: 0.13, alpha: 1)

func serif(_ size: CGFloat, italic: Bool = false) -> NSFont {
    NSFont(name: italic ? "Baskerville-Italic" : "Baskerville", size: size)!
}

func sans(_ size: CGFloat, medium: Bool = false) -> NSFont {
    NSFont(name: medium ? "AvenirNext-DemiBold" : "AvenirNext-Regular", size: size)!
}

enum Align { case left, right }

struct Canvas {
    let context: CGContext

    func text(
        _ string: String, x: CGFloat, y: CGFloat, font: NSFont,
        color: NSColor = ink, align: Align = .left, tracking: CGFloat = 0
    ) {
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: color, .ligature: 0,
        ]
        if tracking != 0 { attributes[.kern] = tracking }
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: string, attributes: attributes))
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        context.textPosition = CGPoint(x: align == .left ? x : x - width, y: y)
        CTLineDraw(line, context)
    }

    func rule(y: CGFloat, from: CGFloat = left, color: NSColor = soft, weight: CGFloat = 0.5) {
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(weight)
        context.strokeLineSegments(between: [CGPoint(x: from, y: y), CGPoint(x: right, y: y)])
    }
}

func drawMasthead(_ invoice: Invoice, on canvas: Canvas) {
    canvas.text("MARLOW & FINCH", x: left, y: 535, font: serif(17), tracking: 1.2)
    canvas.text(invoice.title, x: right, y: 535, font: serif(28, italic: true),
                color: accent, align: .right)
    canvas.text("Print studio, 18 Alder Lane, Portland, OR 97205", x: left, y: 516,
                font: sans(10), color: soft)
    canvas.rule(y: 503, color: accent, weight: 0.8)
}

/// Draws the label and value pairs, returning the baseline of the last one.
func drawDetails(_ invoice: Invoice, on canvas: Canvas) -> CGFloat {
    let pairs: [(String, String?)] = [
        ("Invoice no.", invoice.number),
        ("Issued", invoice.issued.map { formatted($0, "MMMM d, yyyy") }),
        ("Due", formatted(invoice.due, "MMMM d, yyyy")),
        ("PO number", invoice.po),
    ]
    let present = pairs.compactMap { label, value in value.map { (label, $0) } }
    for (row, pair) in present.enumerated() {
        let y = 482 - CGFloat(row) * 15
        canvas.text(pair.0, x: left, y: y, font: sans(10), color: soft)
        canvas.text(pair.1, x: left + 72, y: y, font: sans(10))
    }
    return 482 - CGFloat(present.count - 1) * 15
}

/// Draws the client block, returning the baseline of its last line.
func drawBillTo(_ client: Client, top: CGFloat, on canvas: Canvas) -> CGFloat {
    canvas.text("Bill to", x: left, y: top, font: serif(12, italic: true), color: accent)
    canvas.text(client.name, x: left, y: top - 17, font: sans(11, medium: true))
    let address = [client.street, client.suite, client.city].compactMap { $0 }
    for (row, line) in address.enumerated() {
        canvas.text(line, x: left, y: top - 31 - CGFloat(row) * 13.5, font: sans(10))
    }
    return top - 31 - CGFloat(address.count - 1) * 13.5
}

/// Draws the line items, returning the position of the closing rule.
func drawTable(_ invoice: Invoice, top: CGFloat, on canvas: Canvas) -> CGFloat {
    let heading = sans(10, medium: true)
    canvas.text("Description", x: left, y: top, font: heading, color: soft)
    canvas.text("Qty", x: quantityEdge, y: top, font: heading, color: soft, align: .right)
    canvas.text("Rate", x: rateEdge, y: top, font: heading, color: soft, align: .right)
    canvas.text("Amount", x: right, y: top, font: heading, color: soft, align: .right)
    canvas.rule(y: top - 7, color: ink)
    for (row, item) in invoice.items.enumerated() {
        let y = top - 23 - CGFloat(row) * 17
        canvas.text(item.text, x: left, y: y, font: sans(10))
        canvas.text(String(item.quantity), x: quantityEdge, y: y, font: sans(10), align: .right)
        canvas.text(money(item.rate, invoice.currency), x: rateEdge, y: y,
                    font: sans(10), align: .right)
        canvas.text(money(item.amount, invoice.currency), x: right, y: y,
                    font: sans(10), align: .right)
    }
    let bottom = top - 23 - CGFloat(invoice.items.count - 1) * 17 - 9
    canvas.rule(y: bottom)
    return bottom
}

func drawTotals(_ invoice: Invoice, top: CGFloat, on canvas: Canvas) {
    let column: CGFloat = 236
    var rows = [("Subtotal", money(invoice.subtotal, invoice.currency))]
    if invoice.discount != 0 {
        rows.append(("Discount", money(-invoice.discount, invoice.currency)))
    }
    if invoice.tax != 0 { rows.append(("Tax", money(invoice.tax, invoice.currency))) }
    for (row, pair) in rows.enumerated() {
        let y = top - 17 - CGFloat(row) * 15
        canvas.text(pair.0, x: column, y: y, font: sans(10), color: soft)
        canvas.text(pair.1, x: right, y: y, font: sans(10), align: .right)
    }
    let y = top - 17 - CGFloat(rows.count) * 15 - 12
    canvas.rule(y: y + 18, from: column, color: accent, weight: 0.8)
    canvas.text("Total due", x: column, y: y, font: serif(14), color: accent)
    canvas.text(money(invoice.total, invoice.currency), x: right, y: y,
                font: sans(14, medium: true), color: accent, align: .right)
}

func draw(_ invoice: Invoice, on canvas: Canvas) {
    canvas.context.setFillColor(NSColor.white.cgColor)
    canvas.context.fill(page)
    drawMasthead(invoice, on: canvas)
    let detailsEnd = drawDetails(invoice, on: canvas)
    let addressEnd = drawBillTo(invoice.client, top: detailsEnd - 28, on: canvas)
    let tableEnd = drawTable(invoice, top: addressEnd - 32, on: canvas)
    drawTotals(invoice, top: tableEnd, on: canvas)
    canvas.rule(y: 58)
    canvas.text(invoice.closing, x: left, y: 40, font: serif(11, italic: true), color: soft)
}

// MARK: - Output

func writePDF(_ invoice: Invoice, to url: URL) throws {
    var box = page
    let info = [kCGPDFContextTitle: "\(invoice.title) \(invoice.number)"] as CFDictionary
    guard let context = CGContext(url as CFURL, mediaBox: &box, info) else {
        throw CocoaError(.fileWriteUnknown)
    }
    context.beginPDFPage(nil)
    draw(invoice, on: Canvas(context: context))
    context.endPDFPage()
    context.closePDF()
}

func truthRecord(_ invoice: Invoice) -> [String: Any] {
    let issued: Any = invoice.issued.map { formatted($0, "yyyy-MM-dd") } ?? NSNull()
    let note: Any = invoice.note ?? NSNull()
    return [
        "file": invoice.file,
        "client": invoice.client.name,
        "number": invoice.number,
        "issued": issued,
        "due": formatted(invoice.due, "yyyy-MM-dd"),
        "currency": invoice.currency,
        "total": decimal(invoice.total, grouped: false),
        "note": note,
    ]
}

func generate() throws {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
    let samples = root.appendingPathComponent("Samples")
    let folder = samples.appendingPathComponent("Invoices")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

    let invoices = makeInvoices()
    for invoice in invoices {
        try writePDF(invoice, to: folder.appendingPathComponent(invoice.file))
    }
    let truth = try JSONSerialization.data(
        withJSONObject: invoices.map(truthRecord),
        options: [.prettyPrinted, .sortedKeys])
    try truth.write(to: samples.appendingPathComponent("truth.json"))
    print("Wrote \(invoices.count) invoices to \(folder.path)")
}

do {
    try generate()
} catch {
    FileHandle.standardError.write(Data("Could not write invoices: \(error)\n".utf8))
    exit(1)
}
