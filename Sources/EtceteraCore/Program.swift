/// Fills one column: given a document, produces the text for its cell.
struct Program: Hashable, Sendable {
    enum Expression: Hashable, Sendable {
        case extract(Extraction, Transform)
        case constant(String)
        case counter(start: Int, step: Int)
    }

    let expression: Expression
    /// Lower is a more natural explanation. See `ProgramCost`.
    let cost: Double

    init(_ expression: Expression) {
        self.expression = expression
        cost = ProgramCost.cost(of: expression)
    }

    struct Output {
        let text: String
        /// The untouched text and where it was found, when the value came from the page.
        let raw: String?
        let span: Span?
    }

    func run(on document: SourceDocument, position: Int) -> Output? {
        switch expression {
        case .extract(let extraction, let transform):
            guard let span = extraction.span(in: document) else { return nil }
            let raw = document.string(span)
            return transform.apply(to: raw).map { Output(text: $0, raw: raw, span: span) }
        case .constant(let value):
            return Output(text: value, raw: nil, span: nil)
        case .counter(let start, let step):
            return Output(text: String(start + step * position), raw: nil, span: nil)
        }
    }

    var readsDocument: Bool {
        if case .extract = expression { true } else { false }
    }
}

/// Prefers explanations a person would give: "after Total due" over "the ninth line".
enum ProgramCost {
    static func cost(of expression: Program.Expression) -> Double {
        switch expression {
        case .extract(let extraction, let transform):
            cost(of: extraction.locator) + extraction.cuts.map(cost).reduce(0, +) + cost(of: transform)
        case .constant: 1.2
        case .counter(_, let step): step == 1 ? 1.2 : 3
        }
    }

    private static func cost(of locator: Locator) -> Double {
        switch locator {
        case .after(let label, let startsLine, _):
            // Words in the middle of a line are more likely to be somebody's data than a label.
            (startsLine ? 0 : 0.15) + (label.count > 3 ? 0.2 : 0)
        case .near(_, let offset, _): offset > 0 ? 0.7 + 0.3 * Double(offset) : 1.1 - 0.3 * Double(offset)
        case .fileName: 1.5
        case .line(let index): index < 0 ? 2.2 : 2
        case .anywhere: 2.5
        }
    }

    private static func cost(of cut: Cut) -> Double {
        switch cut {
        case .token(_, let position): 0.2 + 0.1 * distance(position)
        case .field(_, let position): 0.3 + 0.1 * distance(position)
        case .until: 0.3
        }
    }

    private static func cost(of transform: Transform) -> Double {
        switch transform {
        case .identity: 0
        case .amount(let style): style.fraction == .asWritten ? 0.1 : 0.2
        case .date: 0.1
        case .uppercased, .lowercased, .titleCased: 0.3
        }
    }

    private static func distance(_ position: Int) -> Double {
        Double(position < 0 ? -position - 1 : position)
    }
}
