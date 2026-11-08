import XCTest
@testable import Daybook

final class MonthGridTests: XCTestCase {
    private let sunday = 1, monday = 2

    private func strings(_ cells: [MonthGrid.Cell]) -> [String] { cells.map(\.day.string) }

    func testAlwaysFortyTwoConsecutiveDaysOnTheRightWeekday() {
        for year in 1999...2031 {
            for month in 1...12 {
                for firstWeekday in 1...7 {
                    let target = YearMonth(year: year, month: month)
                    let cells = MonthGrid.cells(for: target, firstWeekday: firstWeekday)
                    XCTAssertEqual(cells.count, 42)
                    XCTAssertEqual(cells[0].day.weekday, firstWeekday, "\(year)-\(month)")
                    for (first, second) in zip(cells, cells.dropFirst()) {
                        XCTAssertEqual(second.day.dayNumber - first.day.dayNumber, 1)
                    }
                    let inMonth = cells.filter(\.isInMonth)
                    XCTAssertEqual(inMonth.count, target.dayCount)
                    XCTAssertEqual(inMonth.first?.day, target.firstDay)
                    XCTAssertTrue(cells[0...6].contains { $0.day == target.firstDay }, "The 1st belongs in the first row.")
                }
            }
        }
    }

    func testSundayFirst() {
        // November 2026 starts on a Sunday, so nothing comes before it.
        let cells = MonthGrid.cells(for: YearMonth(year: 2026, month: 11), firstWeekday: sunday)
        XCTAssertEqual(cells[0].day.string, "2026-11-01")
        XCTAssertTrue(cells[0].isInMonth)
        XCTAssertEqual(cells[29].day.string, "2026-11-30")
        XCTAssertEqual(cells[30].day.string, "2026-12-01")
        XCTAssertFalse(cells[30].isInMonth)
        XCTAssertEqual(cells[41].day.string, "2026-12-12")
    }

    func testMondayFirst() {
        // The same month needs six days of October when the week starts on Monday.
        let cells = MonthGrid.cells(for: YearMonth(year: 2026, month: 11), firstWeekday: monday)
        XCTAssertEqual(cells[0].day.string, "2026-10-26")
        XCTAssertFalse(cells[0].isInMonth)
        XCTAssertEqual(cells[6].day.string, "2026-11-01")
        XCTAssertTrue(cells[6].isInMonth)
        XCTAssertEqual(cells[41].day.string, "2026-12-06")
    }

    func testLeapFebruary() {
        let leap = MonthGrid.cells(for: YearMonth(year: 2028, month: 2), firstWeekday: sunday)
        XCTAssertTrue(strings(leap).contains("2028-02-29"))
        XCTAssertEqual(leap.filter(\.isInMonth).count, 29)
        XCTAssertEqual(leap.filter(\.isInMonth).last?.day.string, "2028-02-29")
        XCTAssertEqual(leap.first { !$0.isInMonth && $0.day > CalendarDay(string: "2028-02-29")! }?.day.string, "2028-03-01")

        let ordinary = MonthGrid.cells(for: YearMonth(year: 2027, month: 2), firstWeekday: sunday)
        XCTAssertFalse(strings(ordinary).contains("2027-02-29"))
        XCTAssertEqual(ordinary.filter(\.isInMonth).count, 28)

        let centuryLeap = MonthGrid.cells(for: YearMonth(year: 2000, month: 2), firstWeekday: monday)
        XCTAssertEqual(centuryLeap.filter(\.isInMonth).count, 29)
        let centuryNot = MonthGrid.cells(for: YearMonth(year: 2100, month: 2), firstWeekday: monday)
        XCTAssertEqual(centuryNot.filter(\.isInMonth).count, 28)
    }

    func testMonthsThatNeedAllSixRows() {
        // August 2026 starts on Saturday and has 31 days, so it really uses the sixth row when Sunday comes first.
        let august = MonthGrid.cells(for: YearMonth(year: 2026, month: 8), firstWeekday: sunday)
        XCTAssertEqual(august[0].day.string, "2026-07-26")
        XCTAssertEqual(august[6].day.string, "2026-08-01")
        XCTAssertEqual(august[36].day.string, "2026-08-31")
        XCTAssertTrue(august[35].isInMonth, "The sixth row starts inside the month.")

        // February 2026 starts on Sunday with 28 days: it fills exactly four rows, and the rest is padding.
        let february = MonthGrid.cells(for: YearMonth(year: 2026, month: 2), firstWeekday: sunday)
        XCTAssertEqual(february[27].day.string, "2026-02-28")
        XCTAssertEqual(february[28].day.string, "2026-03-01")
        XCTAssertEqual(february.count, 42, "Six rows even so.")

        // Monday first turns a different month into a six-row month.
        let may = MonthGrid.cells(for: YearMonth(year: 2027, month: 5), firstWeekday: monday)
        XCTAssertEqual(may[5].day.string, "2027-05-01")
        XCTAssertEqual(may[35].day.string, "2027-05-31")
    }

    /// November 2026 contains a 25-hour day in America/Chicago. Whichever time zone runs this,
    /// every date must appear exactly once.
    func testNovember2026HasEveryDateExactlyOnce() {
        for firstWeekday in [sunday, monday] {
            let cells = MonthGrid.cells(for: YearMonth(year: 2026, month: 11), firstWeekday: firstWeekday)
            let dates = strings(cells)
            XCTAssertEqual(Set(dates).count, 42, "No date repeats.")
            let november = cells.filter(\.isInMonth).map(\.day.day)
            XCTAssertEqual(november, Array(1...30), "Every date in order, none skipped or doubled.")
        }
    }

    func testMarch2027HasEveryDateExactlyOnce() {
        // The 23-hour day, the other way round.
        let cells = MonthGrid.cells(for: YearMonth(year: 2027, month: 3), firstWeekday: sunday)
        XCTAssertEqual(cells.filter(\.isInMonth).map(\.day.day), Array(1...31))
        XCTAssertEqual(Set(strings(cells)).count, 42)
    }

    func testWeekdayLetters() {
        XCTAssertEqual(MonthGrid.weekdayLetters(firstWeekday: sunday), ["S", "M", "T", "W", "T", "F", "S"])
        XCTAssertEqual(MonthGrid.weekdayLetters(firstWeekday: monday), ["M", "T", "W", "T", "F", "S", "S"])
        XCTAssertEqual(MonthGrid.weekdayLetters(firstWeekday: 7), ["S", "S", "M", "T", "W", "T", "F"])
    }

    func testDefaultSelection() {
        let today = CalendarDay(string: "2026-11-18")!
        XCTAssertEqual(MonthGrid.defaultSelection(in: YearMonth(year: 2026, month: 11), today: today), today)
        XCTAssertEqual(MonthGrid.defaultSelection(in: YearMonth(year: 2026, month: 12), today: today), CalendarDay(string: "2026-12-01"))
        XCTAssertEqual(MonthGrid.defaultSelection(in: YearMonth(year: 2025, month: 11), today: today), CalendarDay(string: "2025-11-01"))
    }
}

final class GridMetricsTests: XCTestCase {
    func testCellsStayWithinTheirLimitsOnAnyScreen() {
        for height in stride(from: 300.0, through: 1_400.0, by: 7.0) {
            let metrics = GridMetrics(heightToWindowBottom: height)
            XCTAssertGreaterThanOrEqual(metrics.cellHeight, 44, "A comfortable tap target, at \(height).")
            XCTAssertLessThanOrEqual(metrics.cellHeight, 60, "At \(height).")
            XCTAssertLessThanOrEqual(metrics.discSize + 2 + 5, metrics.cellHeight, "Disc, gap and dot fit in the cell, at \(height).")
            XCTAssertEqual(metrics.gridHeight, metrics.cellHeight * 6)
        }
    }
}

@MainActor
final class CalendarNavigatorTests: XCTestCase {
    private let today = CalendarDay(string: "2026-11-18")!

    func testStartsOnToday() {
        let navigator = CalendarNavigator(today: today)
        XCTAssertEqual(navigator.selected, today)
        XCTAssertEqual(navigator.month, YearMonth(year: 2026, month: 11))
    }

    func testChangingMonthSelectsTheFirst() {
        let navigator = CalendarNavigator(today: today)
        navigator.changeMonth(by: 1)
        XCTAssertEqual(navigator.month, YearMonth(year: 2026, month: 12))
        XCTAssertEqual(navigator.selected, CalendarDay(string: "2026-12-01"))
    }

    func testReturningToTheMonthOfTodaySelectsToday() {
        let navigator = CalendarNavigator(today: today)
        navigator.changeMonth(by: -1)
        XCTAssertEqual(navigator.selected, CalendarDay(string: "2026-10-01"))
        navigator.changeMonth(by: 1)
        XCTAssertEqual(navigator.selected, today)
    }

    func testASwipeArrivesAsAPageChangeAndFollowsTheSameRule() {
        let navigator = CalendarNavigator(today: today)
        navigator.page += 1
        XCTAssertEqual(navigator.selected, CalendarDay(string: "2026-12-01"))
        navigator.page -= 1
        XCTAssertEqual(navigator.selected, today)
    }

    func testTappingAnAdjacentMonthDayMovesThereAndKeepsThatDay() {
        let navigator = CalendarNavigator(today: today)
        let adjacent = CalendarDay(string: "2026-12-05")!
        navigator.select(adjacent)
        XCTAssertEqual(navigator.month, YearMonth(year: 2026, month: 12))
        XCTAssertEqual(navigator.selected, adjacent, "Not reset to the 1st.")
    }

    func testTodayComesBackFromFarAway() {
        let navigator = CalendarNavigator(today: today)
        navigator.jump(to: CalendarDay(string: "2041-06-15")!)
        XCTAssertEqual(navigator.month, YearMonth(year: 2041, month: 6))
        navigator.goToToday()
        XCTAssertEqual(navigator.month, YearMonth(year: 2026, month: 11))
        XCTAssertEqual(navigator.selected, today)
    }

    func testADateThePagerCantReachLeavesThingsAlone() {
        let navigator = CalendarNavigator(today: today)
        navigator.select(CalendarDay(string: "1850-03-01")!)
        XCTAssertEqual(navigator.selected, today)
        XCTAssertEqual(navigator.month, YearMonth(year: 2026, month: 11))
        navigator.jump(to: CalendarDay(string: "2300-03-01")!)
        XCTAssertEqual(navigator.selected, today)
        XCTAssertEqual(navigator.month, YearMonth(year: 2026, month: 11))
    }

    func testMidnightFollowsSomeoneLookingAtToday() {
        let navigator = CalendarNavigator(today: CalendarDay(string: "2026-11-30")!)
        navigator.dayChanged(to: CalendarDay(string: "2026-12-01")!)
        XCTAssertEqual(navigator.selected, CalendarDay(string: "2026-12-01"))
        XCTAssertEqual(navigator.month, YearMonth(year: 2026, month: 12))
    }

    func testMidnightLeavesAnotherSelectionAlone() {
        let navigator = CalendarNavigator(today: today)
        let other = CalendarDay(string: "2026-11-25")!
        navigator.select(other)
        navigator.dayChanged(to: today.adding(days: 1))
        XCTAssertEqual(navigator.selected, other)
        XCTAssertEqual(navigator.today, today.adding(days: 1))
    }
}
