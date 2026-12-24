import Foundation

/// Which number comes first in dates such as `03/04/2026`.
enum DateOrder: Hashable, Sendable, CaseIterable { case monthFirst, dayFirst }

/// A day without a time or a time zone.
struct CalendarDay: Hashable, Sendable {
    let year: Int
    let month: Int
    let day: Int
}

/// A written form of a day, such as `yyyy-MM-dd` or `MMM d, yyyy`.
struct DateLayout: Hashable, Sendable {
    let pattern: String

    init(_ pattern: String) { self.pattern = pattern }

    /// Layouts people type into spreadsheets, most common first.
    static let common = [
        "yyyy-MM-dd", "M/d/yyyy", "MM/dd/yyyy", "d/M/yyyy", "dd/MM/yyyy", "MMMM d, yyyy", "MMM d, yyyy",
        "d MMMM yyyy", "d MMM yyyy", "dd MMM yyyy", "dd-MMM-yyyy", "d-MMM-yyyy", "MMMM d yyyy", "MMM d yyyy",
        "MMM dd, yyyy", "MMMM dd, yyyy", "yyyy/MM/dd", "yyyy.MM.dd", "dd.MM.yyyy", "d.M.yyyy", "MM-dd-yyyy", "dd-MM-yyyy",
        "M/d/yy", "MM/dd/yy", "d/M/yy", "dd/MM/yy", "dd.MM.yy", "yyyyMMdd",
        "MMMM d", "MMM d", "d MMM", "d MMMM", "M/d", "MM/dd", "d/M", "dd/MM", "MMMM yyyy", "MMM yyyy", "yyyy-MM", "MM/yyyy",
        "MMMM", "MMM", "yyyy",
    ].map(DateLayout.init)
}

extension CalendarDay {
    static let monthNames = [
        "January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
        "November", "December",
    ]

    /// Reads a complete date. Returns nil for days that do not exist.
    init?(_ text: String, order: DateOrder) {
        let parts = text.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        guard parts.count == 3 else { return nil }
        let reading: (year: String, month: String, day: String)
        if parts[0].count == 4, parts[0].first?.isNumber == true {
            reading = (parts[0], parts[1], parts[2])
        } else if parts[0].first?.isLetter == true {
            reading = (parts[2], parts[0], parts[1])
        } else if parts[1].first?.isLetter == true || order == .dayFirst {
            reading = (parts[2], parts[1], parts[0])
        } else {
            reading = (parts[2], parts[0], parts[1])
        }
        guard let year = Self.year(reading.year), let month = Self.month(reading.month),
            let day = Self.number(reading.day), (1...Self.length(of: month, in: year)).contains(day)
        else { return nil }
        self.init(year: year, month: month, day: day)
    }

    func formatted(_ layout: DateLayout) -> String {
        var output = "", rest = Substring(layout.pattern)
        while let letter = rest.first {
            let run = rest.prefix { $0 == letter }
            rest = rest.dropFirst(run.count)
            output += field(letter, width: run.count) ?? String(run)
        }
        return output
    }

    private func field(_ letter: Character, width: Int) -> String? {
        switch (letter, width) {
        case ("y", 4): String(year)
        case ("y", 2): Self.padded(year % 100)
        case ("M", 4): Self.monthNames[month - 1]
        case ("M", 3): String(Self.monthNames[month - 1].prefix(3))
        case ("M", 2): Self.padded(month)
        case ("M", 1): String(month)
        case ("d", 2): Self.padded(day)
        case ("d", 1): String(day)
        default: nil
        }
    }

    /// Two-digit years from here on are read as 19xx.
    private static let firstYearOfLastCentury = 70

    private static func padded(_ value: Int) -> String { value < 10 ? "0\(value)" : String(value) }

    private static func year(_ text: String) -> Int? {
        guard let value = number(text) else { return nil }
        return switch text.count {
        case 4: value
        case 2: (value < firstYearOfLastCentury ? 2000 : 1900) + value
        default: nil
        }
    }

    private static func month(_ text: String) -> Int? {
        if let value = number(text) { return (1...12).contains(value) ? value : nil }
        let name = text.lowercased()
        guard name.count >= 3 else { return nil }
        return monthNames.firstIndex { $0.lowercased().hasPrefix(name) || (name == "sept" && $0 == "September") }
            .map { $0 + 1 }
    }

    /// Reads "8" and "8th".
    private static func number(_ text: String) -> Int? {
        let suffixes = ["st", "nd", "rd", "th"]
        let digits = suffixes.contains { text.lowercased().hasSuffix($0) } ? String(text.dropLast(2)) : text
        return digits.allSatisfy(\.isASCII) ? Int(digits) : nil
    }

    private static func length(of month: Int, in year: Int) -> Int {
        switch month {
        case 2: year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }
}
