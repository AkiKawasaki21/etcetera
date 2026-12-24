extension Program {
    /// The rule in plain words, such as: after “Total due”, as a plain number.
    var summary: String {
        switch expression {
        case .constant(let value): "always “\(value)”"
        case .counter(_, let step): step == 1 ? "counting up" : "counting in steps of \(step)"
        case .extract(let extraction, let transform):
            [(extraction.cuts.map(\.summary) + [extraction.locator.summary]).joined(separator: " "), transform.summary]
                .filter { !$0.isEmpty }
                .joined(separator: ", ")
        }
    }
}

extension Locator {
    fileprivate var summary: String {
        switch self {
        case .after(let label, _, _): "after “\(label.joined(separator: " "))”"
        case .near(let label, let offset, _):
            Self.lines(offset) + " “\(label.joined(separator: " "))”"
        case .line(let index): index < 0 ? "line \(-index) from the end" : "line \(index + 1)"
        case .anywhere: "on the page"
        case .fileName: "from the file name"
        }
    }

    private static func lines(_ offset: Int) -> String {
        let place = offset > 0 ? "below" : "above"
        return abs(offset) == 1 ? "the line \(place)" : "\(abs(offset)) lines \(place)"
    }
}

extension Cut {
    fileprivate var summary: String {
        switch self {
        case .token(let kind, _): "the \(kind)"
        case .field(_, let position): position == 0 ? "the first part" : position == -1 ? "the last part" : "part"
        case .until(let word): "up to “\(word)”"
        }
    }
}

extension Transform {
    fileprivate var summary: String {
        switch self {
        case .identity: ""
        case .uppercased: "in capitals"
        case .lowercased: "in lower case"
        case .titleCased: "with capital initials"
        case .amount(let style): style.keepsSymbol ? "tidied up" : "as a plain number"
        case .date(_, let layout): "as \(layout.pattern)"
        }
    }
}
