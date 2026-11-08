import XCTest
@testable import Daybook

final class CalendarDayTests: XCTestCase {
    private func day(_ text: String) -> CalendarDay { CalendarDay(string: text)! }

    func testParsesAndPrints() {
        XCTAssertEqual(CalendarDay(string: "2026-11-01"), CalendarDay(year: 2026, month: 11, day: 1))
        XCTAssertEqual(day("2026-03-07").string, "2026-03-07")
        XCTAssertEqual(day("0999-01-02").string, "0999-01-02")
    }

    func testRejectsAnythingElse() {
        let bad = ["", "2026", "2026-1-1", "2026-13-01", "2026-00-10", "2026-11-00", "2026-11-31", "2026-02-29",
                   "2026/11/01", "26-11-01", "2026-11-01T00:00:00Z", " 2026-11-01", "2026-11-01 ", "２０２６-11-01", "abcd-ef-gh"]
        for text in bad {
            XCTAssertNil(CalendarDay(string: text), text)
        }
    }

    func testLeapYears() {
        XCTAssertNotNil(CalendarDay(string: "2028-02-29"))
        XCTAssertNotNil(CalendarDay(string: "2000-02-29"))
        XCTAssertNil(CalendarDay(string: "1900-02-29"))
        XCTAssertNil(CalendarDay(string: "2100-02-29"))
        XCTAssertEqual(CalendarDay.daysIn(month: 2, year: 2028), 29)
        XCTAssertEqual(CalendarDay.daysIn(month: 2, year: 2027), 28)
    }

    func testArithmeticCrossesMonthsAndYears() {
        XCTAssertEqual(day("2026-11-30").adding(days: 1), day("2026-12-01"))
        XCTAssertEqual(day("2026-12-31").adding(days: 1), day("2027-01-01"))
        XCTAssertEqual(day("2027-01-01").adding(days: -1), day("2026-12-31"))
        XCTAssertEqual(day("2028-02-28").adding(days: 1), day("2028-02-29"))
        XCTAssertEqual(day("2028-02-29").adding(days: 1), day("2028-03-01"))
        XCTAssertEqual(day("2027-02-28").adding(days: 1), day("2027-03-01"))
    }

    func testDaylightSavingDaysAreOrdinaryDays() {
        // 2026-11-01 is 25 hours long in America/Chicago and 2027-03-14 is 23. Neither matters here.
        XCTAssertEqual(day("2026-11-01").adding(days: 1), day("2026-11-02"))
        XCTAssertEqual(day("2026-11-02").adding(days: -1), day("2026-11-01"))
        XCTAssertEqual(day("2027-03-14").adding(days: 1), day("2027-03-15"))
        XCTAssertEqual(day("2026-11-02").dayNumber - day("2026-11-01").dayNumber, 1)
    }

    func testWeekdays() {
        XCTAssertEqual(day("1970-01-01").weekday, 5) // Thursday
        XCTAssertEqual(day("2026-11-01").weekday, 1) // Sunday
        XCTAssertEqual(day("2026-11-05").weekday, 5) // Thursday
        XCTAssertEqual(day("2026-11-07").weekday, 7) // Saturday
        XCTAssertEqual(day("1969-12-31").weekday, 4) // Wednesday, before day zero
    }

    /// Checks the hand-written arithmetic against Foundation for every day of 40 years.
    func testAgreesWithFoundationEveryDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        var components = DateComponents(year: 2000, month: 1, day: 1)
        var date = calendar.date(from: components)!
        var current = day("2000-01-01")
        for _ in 0..<(365 * 40) {
            components = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
            XCTAssertEqual(current.year, components.year)
            XCTAssertEqual(current.month, components.month)
            XCTAssertEqual(current.day, components.day)
            XCTAssertEqual(current.weekday, components.weekday)
            XCTAssertEqual(CalendarDay(dayNumber: current.dayNumber), current)
            date = calendar.date(byAdding: .day, value: 1, to: date)!
            current = current.adding(days: 1)
        }
    }

    func testOrdering() {
        XCTAssertLessThan(day("2026-11-01"), day("2026-11-02"))
        XCTAssertLessThan(day("2026-10-31"), day("2026-11-01"))
        XCTAssertLessThan(day("2025-12-31"), day("2026-01-01"))
    }

    func testLocalDayOfAnInstant() throws {
        let instant = try XCTUnwrap(Timestamp.parse("2026-11-01T03:00:00Z"))
        let chicago = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let tokyo = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        XCTAssertEqual(CalendarDay.containing(instant, timeZone: chicago), day("2026-10-31"))
        XCTAssertEqual(CalendarDay.containing(instant, timeZone: tokyo), day("2026-11-01"))
        XCTAssertEqual(CalendarDay.minuteOfDay(instant, timeZone: chicago), 22 * 60)
        XCTAssertEqual(CalendarDay.minuteOfDay(instant, timeZone: tokyo), 12 * 60)
    }

    func testTheRepeatedHourOnFallBackDay() throws {
        // Clocks in Chicago read 1:30 AM twice on 2026-11-01: at 06:30 and at 07:30 UTC.
        let chicago = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        for text in ["2026-11-01T06:30:00Z", "2026-11-01T07:30:00Z"] {
            let instant = try XCTUnwrap(Timestamp.parse(text))
            XCTAssertEqual(CalendarDay.containing(instant, timeZone: chicago), day("2026-11-01"))
            XCTAssertEqual(CalendarDay.minuteOfDay(instant, timeZone: chicago), 90)
        }
        // The last minute of that long day is still that day.
        let late = try XCTUnwrap(Timestamp.parse("2026-11-02T05:59:00Z"))
        XCTAssertEqual(CalendarDay.containing(late, timeZone: chicago), day("2026-11-01"))
    }

    func testAlwaysGregorianEvenOnABuddhistDevice() throws {
        // `containing` builds its own calendar, whatever the device has set.
        let instant = try XCTUnwrap(Timestamp.parse("2026-11-01T12:00:00Z"))
        XCTAssertEqual(CalendarDay.containing(instant, timeZone: .gmt).year, 2026)
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = .gmt
        XCTAssertEqual(buddhist.component(.year, from: instant), 2569, "This is the mistake being avoided.")
    }

    // MARK: - YearMonth

    func testYearMonth() {
        let november = YearMonth(year: 2026, month: 11)
        XCTAssertEqual(YearMonth(index: november.index), november)
        XCTAssertEqual(november.adding(months: 2), YearMonth(year: 2027, month: 1))
        XCTAssertEqual(november.adding(months: -11), YearMonth(year: 2025, month: 12))
        XCTAssertEqual(november.firstDay, day("2026-11-01"))
        XCTAssertEqual(november.dayCount, 30)
        XCTAssertEqual(november.name, "November")
        XCTAssertTrue(november.contains(day("2026-11-30")))
        XCTAssertFalse(november.contains(day("2026-12-01")))
    }

    // MARK: - WallClock

    func testWallClockRoundTripsEveryMinuteOfADaylightSavingDay() {
        // 2:30 AM doesn't exist in Chicago on 2027-03-14 and 1:30 AM happens twice on 2026-11-01.
        // The editor works in UTC, so neither can move.
        for text in ["2027-03-14", "2026-11-01"] {
            let target = day(text)
            for minutes in 0..<1_440 {
                let parts = WallClock.parts(of: WallClock.date(day: target, minutes: minutes))
                XCTAssertEqual(parts.day, target)
                XCTAssertEqual(parts.minutes, minutes)
            }
        }
    }

    func testWallClockBeforeTheEpoch() {
        let parts = WallClock.parts(of: WallClock.date(day: day("1969-12-31"), minutes: 1_439))
        XCTAssertEqual(parts.day, day("1969-12-31"))
        XCTAssertEqual(parts.minutes, 1_439)
    }

    // MARK: - Timestamps

    func testTimestampAcceptsFractionalAndNot() throws {
        let plain = try XCTUnwrap(Timestamp.parse("2026-09-01T08:15:30Z"))
        let fractional = try XCTUnwrap(Timestamp.parse("2026-09-01T08:15:30.000Z"))
        XCTAssertEqual(plain, fractional)
        XCTAssertEqual(plain.timeIntervalSince1970, 1_788_250_530)

        let withMillis = try XCTUnwrap(Timestamp.parse("2026-10-23T17:45:12.250Z"))
        XCTAssertEqual(withMillis.timeIntervalSince1970.truncatingRemainder(dividingBy: 1), 0.25, accuracy: 0.000_01)
    }

    func testTimestampFractionDigitsAndOffsets() throws {
        let base = try XCTUnwrap(Timestamp.parse("2026-11-01T18:30:00Z"))
        XCTAssertEqual(try XCTUnwrap(Timestamp.parse("2026-11-01T18:30:00.5Z")).timeIntervalSince(base), 0.5, accuracy: 0.000_1)
        XCTAssertEqual(try XCTUnwrap(Timestamp.parse("2026-11-01T18:30:00.25Z")).timeIntervalSince(base), 0.25, accuracy: 0.000_1)
        XCTAssertEqual(try XCTUnwrap(Timestamp.parse("2026-11-01T18:30:00.123456Z")).timeIntervalSince(base), 0.123, accuracy: 0.000_1)
        XCTAssertEqual(Timestamp.parse("2026-11-01T12:30:00-06:00"), base)
        XCTAssertEqual(Timestamp.parse("2026-11-02T02:30:00+08:00"), base)
        XCTAssertEqual(Timestamp.parse("2026-11-01T18:30:00+00:00"), base)
    }

    func testTimestampRejectsMalformedText() {
        let bad = ["", "yesterday", "2026-11-01", "2026-11-01T18:30:00", "2026-11-01 18:30:00Z", "2026-11-01T18:30Z",
                   "2026-13-01T18:30:00Z", "2026-02-30T18:30:00Z", "2026-11-01T24:00:00Z", "2026-11-01T18:60:00Z",
                   "2026-11-01T18:30:60Z", "2026-11-01T18:30:00.Z", "2026-11-01T18:30:00z", "2026-11-01T18:30:00ZZ",
                   "2026-11-01T18:30:00+0600", "2026-11-01T18:30:00+6:00", "1762021800"]
        for text in bad {
            XCTAssertNil(Timestamp.parse(text), text)
        }
    }

    func testTimestampWritesFractionalUTC() throws {
        XCTAssertEqual(Timestamp.format(Date(timeIntervalSince1970: 0)), "1970-01-01T00:00:00.000Z")
        XCTAssertEqual(Timestamp.format(try XCTUnwrap(Timestamp.parse("2026-10-23T17:45:12.250Z"))), "2026-10-23T17:45:12.250Z")
        XCTAssertEqual(Timestamp.format(try XCTUnwrap(Timestamp.parse("2026-09-01T08:15:30Z"))), "2026-09-01T08:15:30.000Z")
        XCTAssertEqual(Timestamp.format(Date(timeIntervalSince1970: -0.5)), "1969-12-31T23:59:59.500Z")
    }

    func testRoundedInstantSurvivesAWriteAndRead() throws {
        for seconds in [1_788_250_530.1234567, 0.0004, 1_700_000_000.9996, 1_762_021_800.0] {
            let rounded = Timestamp.rounded(Date(timeIntervalSince1970: seconds))
            XCTAssertEqual(Timestamp.parse(Timestamp.format(rounded)), rounded)
        }
    }

    /// Review L1. An offset could carry an instant past the years the format can write: `0000-01-01T00:00+01:00` was
    /// written back as `00-1-12-31T23:00:00.000Z`, `9999-12-31T23:30-01:00` as `10000-01-01T00:30:00.000Z`, and
    /// neither read again, so the next launch set the whole store aside. The edges are the website's.
    func testTimestampKeepsToTheInstantsTheFormatCanWriteBack() throws {
        let outside = ["0000-01-01T00:00:00.000+01:00", "9999-12-31T23:30:00.000-01:00", "0000-12-31T23:59:59.999Z",
                       "9999-01-01T00:00:00.000Z", "0001-01-01T00:30:00+01:00", "9998-12-31T23:30:00-01:00"]
        for text in outside {
            XCTAssertNil(Timestamp.parse(text), text)
        }
        let first = try XCTUnwrap(Timestamp.parse("0001-01-01T00:00:00.000Z"))
        let last = try XCTUnwrap(Timestamp.parse("9998-12-31T23:59:59.999Z"))
        XCTAssertEqual(first, Timestamp.earliest)
        XCTAssertEqual(last, Timestamp.latest)
        XCTAssertEqual(Timestamp.format(first), "0001-01-01T00:00:00.000Z")
        XCTAssertEqual(Timestamp.format(last), "9998-12-31T23:59:59.999Z")
        XCTAssertEqual(Timestamp.parse("0001-01-01T01:00:00+01:00"), first, "An offset that lands on the edge is fine.")
    }

    /// Review L4. The editors' date pickers start the week where the grid does. A bare Gregorian calendar has no
    /// locale and always starts on Sunday. The picker calendar stays Gregorian in the zone it's given.
    func testPickerCalendarTakesTheUsersWeekAndStaysGregorian() throws {
        var user = Calendar(identifier: .buddhist)
        user.locale = Locale(identifier: "en_US")
        user.firstWeekday = 2
        user.minimumDaysInFirstWeek = 4
        let chicago = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))

        let picker = CalendarDay.pickerCalendar(chicago, week: user)
        XCTAssertEqual(picker.identifier, .gregorian)
        XCTAssertEqual(picker.timeZone, chicago)
        XCTAssertEqual(picker.firstWeekday, 2, "Monday, as the user chose, not the locale's Sunday.")
        XCTAssertEqual(picker.minimumDaysInFirstWeek, 4)
        XCTAssertEqual(picker.locale?.identifier, "en_US")

        let wallClock = WallClock.pickerCalendar(week: user)
        XCTAssertEqual(wallClock.identifier, .gregorian)
        XCTAssertEqual(wallClock.timeZone, .gmt, "Event times are edited in UTC, where every day has 24 hours.")
        XCTAssertEqual(wallClock.firstWeekday, 2)
    }
}
