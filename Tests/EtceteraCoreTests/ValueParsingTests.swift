import Testing
@testable import EtceteraCore

struct AmountTests {
    @Test(arguments: [
        ("$1,284.50", "1284.50"), ("-$85.00", "-85.00"), ("$-85.00", "-85.00"),
        ("($85.00)", "-85.00"), ("€940.00", "940.00"), ("1.284,50 €", "1284.50"),
        ("1284", "1284"), ("12,000", "12000"), ("−$85.00", "-85.00"), ("USD 40.10", "40.10"),
    ])
    func `reads amounts however they are written`(written: String, plain: String) throws {
        let amount = try #require(Amount(written))
        let style = AmountStyle(keepsSymbol: false, groups: false, fraction: .asWritten)
        #expect(amount.formatted(style) == plain)
    }

    @Test(arguments: ["", "Total", "MF-2041", "12 apples", "1.2.3", "$"])
    func `rejects text that is not an amount`(text: String) {
        #expect(Amount(text) == nil)
    }

    @Test func `keeps the currency and grouping when asked`() throws {
        let amount = try #require(Amount("$1,284.50"))
        #expect(amount.formatted(AmountStyle(keepsSymbol: true, groups: true, fraction: .trimmed)) == "$1,284.5")
        #expect(amount.symbol == "$")
    }
}

struct CalendarDayTests {
    @Test(arguments: [
        "January 8, 2026", "Jan 8, 2026", "8 January 2026", "8 Jan 2026", "2026-01-08", "1/8/2026", "01/08/2026",
        "08-Jan-2026",
    ])
    func `reads the same day from many layouts`(written: String) {
        let day = CalendarDay(written, order: .monthFirst)
        #expect(day == CalendarDay(year: 2026, month: 1, day: 8))
    }

    @Test func `does not take June or July for a year`() {
        #expect(CalendarDay("July 27, 2026", order: .monthFirst) == CalendarDay(year: 2026, month: 7, day: 27))
        #expect(CalendarDay("June 30, 2026", order: .dayFirst) == CalendarDay(year: 2026, month: 6, day: 30))
    }

    @Test func `reads numeric dates in the order it was told`() {
        #expect(CalendarDay("03/04/2026", order: .dayFirst) == CalendarDay(year: 2026, month: 4, day: 3))
        #expect(CalendarDay("25/04/2026", order: .monthFirst) == nil)
    }

    @Test func `reads two-digit years in the right century`() {
        #expect(CalendarDay("12/31/99", order: .monthFirst)?.year == 1999)
        #expect(CalendarDay("1/8/26", order: .monthFirst)?.year == 2026)
    }

    @Test(arguments: ["February 30, 2026", "2026-13-01", "Harbor", "12"])
    func `rejects impossible days`(written: String) {
        #expect(CalendarDay(written, order: .monthFirst) == nil)
    }

    @Test(arguments: [
        (DateLayout("yyyy-MM-dd"), "2026-01-08"), (DateLayout("M/d/yy"), "1/8/26"),
        (DateLayout("d MMM yyyy"), "8 Jan 2026"), (DateLayout("MMMM d"), "January 8"),
    ])
    func `writes a day in a layout`(layout: DateLayout, expected: String) {
        #expect(CalendarDay(year: 2026, month: 1, day: 8).formatted(layout) == expected)
    }
}
