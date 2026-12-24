import Foundation

/// How the text on the page becomes the text in the cell.
enum Transform: Hashable, Sendable {
    case identity
    case uppercased, lowercased, titleCased
    case amount(AmountStyle)
    case date(DateOrder, DateLayout)

    func apply(to raw: String) -> String? {
        switch self {
        case .identity: raw
        case .uppercased: raw.uppercased()
        case .lowercased: raw.lowercased()
        case .titleCased: Self.titleCase(raw)
        case .amount(let style): Amount(raw)?.formatted(style)
        case .date(let order, let layout): CalendarDay(raw, order: order)?.formatted(layout)
        }
    }

    /// Every transform that turns `raw` into `value`.
    static func solving(_ raw: String, _ value: String) -> [Transform] {
        if raw == value { return [.identity] }
        if raw.caseInsensitiveCompare(value) == .orderedSame {
            return [.uppercased, .lowercased, .titleCased].filter { $0.apply(to: raw) == value }
        }
        return amounts(raw, value) + dates(raw, value)
    }

    private static func amounts(_ raw: String, _ value: String) -> [Transform] {
        guard let source = Amount(raw), let target = Amount(value), source.hasSameValue(as: target) else { return [] }
        return [false, true].flatMap { keepsSymbol in
            [false, true].flatMap { groups in
                [AmountStyle.Fraction.asWritten, .trimmed].map {
                    Transform.amount(AmountStyle(keepsSymbol: keepsSymbol, groups: groups, fraction: $0))
                }
            }
        }.filter { $0.apply(to: raw) == value }
    }

    private static func dates(_ raw: String, _ value: String) -> [Transform] {
        guard raw.count >= 6, value.contains(where: \.isNumber) || value.count >= 3 else { return [] }
        return DateOrder.allCases.flatMap { order -> [Transform] in
            guard let day = CalendarDay(raw, order: order) else { return [] }
            return DateLayout.common.filter { day.formatted($0) == value }.map { .date(order, $0) }
        }
    }

    private static func titleCase(_ text: String) -> String {
        var startsWord = true
        return String(
            text.map { character in
                defer { startsWord = !character.isLetter && character != "'" && character != "’" }
                return Character(startsWord ? character.uppercased() : character.lowercased())
            })
    }
}
