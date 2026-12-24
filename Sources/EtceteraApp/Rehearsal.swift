import EtceteraCore

enum RehearsalPace {
    static let move = 0.34
    static let pause = 0.42
}

/// The first two rows of the sample folder, for people who would rather watch.
/// It only plays the person's part. What Etcetera makes of it is not scripted.
struct Rehearsal {
    struct Step {
        /// The text on the page.
        let copied: String
        /// What the person types for it.
        let written: String
        let address: CellAddress
    }

    struct Invoice {
        let file: String
        let steps: [Step]
    }

    static let sample = [
        invoice("invoice-001.pdf", row: 0, [
            ("Harbor & Vine", "Harbor & Vine"), ("MF-2041", "MF-2041"), ("January 9, 2026", "2026-01-09"),
            ("Total due $333.00", "333.00"),
        ]),
        invoice("invoice-002.pdf", row: 1, [
            ("Studio Okafor", "Studio Okafor"), ("MF-2042", "MF-2042"), ("January 18, 2026", "2026-01-18"),
            ("Total due $983.34", "983.34"),
        ]),
    ]

    private static func invoice(_ file: String, row: Int, _ values: [(String, String)]) -> Invoice {
        Invoice(
            file: file,
            steps: values.enumerated().map { column, value in
                Step(copied: value.0, written: value.1, address: CellAddress(row: row, column: column))
            })
    }
}
