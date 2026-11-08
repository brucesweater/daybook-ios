import XCTest
@testable import Daybook

private let minute: TimeInterval = 60
private let hour: TimeInterval = 3_600
private let day: TimeInterval = 86_400

final class WordingTests: XCTestCase {
    // MARK: - Age table

    /// Every row of the spec's table, with both sides of each boundary.
    func testAgeTable() {
        let table: [(TimeInterval, String)] = [
            // Clock skew never reads as negative.
            (-500, "Assigned just now"),
            (0, "Assigned just now"),
            (1, "Assigned just now"),
            (59, "Assigned just now"),
            (59.999, "Assigned just now"),
            // Exactly at a boundary, the next row.
            (60, "Assigned 1 minute ago"),
            (119, "Assigned 1 minute ago"),
            (119.999, "Assigned 1 minute ago"),
            (120, "Assigned 2 minutes ago"),
            (12 * minute, "Assigned 12 minutes ago"),
            (hour - 1, "Assigned 59 minutes ago"),
            (hour, "Assigned 1 hour ago"),
            (2 * hour - 1, "Assigned 1 hour ago"),
            (2 * hour, "Assigned 2 hours ago"),
            (5 * hour, "Assigned 5 hours ago"),
            (day - 1, "Assigned 23 hours ago"),
            (day, "Assigned 1 day ago"),
            (2 * day - 1, "Assigned 1 day ago"),
            (2 * day, "Assigned 2 days ago"),
            (13 * day, "Assigned 13 days ago"),
            (14 * day - 1, "Assigned 13 days ago"),
            (14 * day, "Assigned 2 weeks ago"),
            (21 * day - 1, "Assigned 2 weeks ago"),
            (21 * day, "Assigned 3 weeks ago"),
            (59 * day, "Assigned 8 weeks ago"),
            (60 * day - 1, "Assigned 8 weeks ago"),
            (60 * day, "Assigned 2 months ago"),
            (90 * day - 1, "Assigned 2 months ago"),
            (90 * day, "Assigned 3 months ago"),
            (360 * day, "Assigned 12 months ago"),
            (365 * day - 1, "Assigned 12 months ago"),
            (365 * day, "Assigned 1 year ago"),
            (2 * 365 * day - 1, "Assigned 1 year ago"),
            (2 * 365 * day, "Assigned 2 years ago"),
            (3 * 365 * day, "Assigned 3 years ago"),
        ]
        for (elapsed, expected) in table {
            XCTAssertEqual(Wording.age(elapsed: elapsed), expected, "elapsed \(elapsed)")
        }
    }

    func testAgeTiers() {
        let table: [(TimeInterval, AgeTier)] = [
            (-10, .fresh),
            (0, .fresh),
            (6 * day, .fresh),
            (7 * day - 1, .fresh),
            (7 * day, .warm),
            (29 * day, .warm),
            (30 * day - 1, .warm),
            (30 * day, .old),
            (400 * day, .old),
        ]
        for (elapsed, expected) in table {
            XCTAssertEqual(AgeTier(elapsed: elapsed), expected, "elapsed \(elapsed)")
        }
    }

    // MARK: - Duration wording

    func testDurationTable() {
        let table: [(TimeInterval, String)] = [
            (-30, "under a minute"),
            (0, "under a minute"),
            (59.9, "under a minute"),
            (60, "1 minute"),
            (5 * minute, "5 minutes"),
            (hour - 1, "59 minutes"),
            (hour, "1 hour"),
            (2 * hour, "2 hours"),
            (day - 1, "23 hours"),
            (day, "1 day"),
            (3 * day, "3 days"),
            (14 * day - 1, "13 days"),
            (14 * day, "2 weeks"),
            (60 * day - 1, "8 weeks"),
            (60 * day, "2 months"),
            (365 * day - 1, "12 months"),
            (365 * day, "1 year"),
            (800 * day, "2 years"),
        ]
        for (elapsed, expected) in table {
            XCTAssertEqual(Wording.duration(elapsed: elapsed), expected, "elapsed \(elapsed)")
        }
    }

    // MARK: - Done line

    func testDoneLineLeavesOutTheCurrentYear() throws {
        let utc = TimeZone.gmt
        let done = try XCTUnwrap(Timestamp.parse("2026-10-31T12:00:00Z"))
        let assigned = done.addingTimeInterval(-3 * day)
        XCTAssertEqual(Wording.doneLine(completedAt: done, assignedAt: assigned, currentYear: 2026, timeZone: utc),
                       "Done Oct 31 · took 3 days")
        XCTAssertEqual(Wording.doneLine(completedAt: done, assignedAt: assigned, currentYear: 2027, timeZone: utc),
                       "Done Oct 31, 2026 · took 3 days")
    }

    func testDoneLineUsesTheLocalDay() throws {
        // Past midnight UTC, still the evening before in Chicago.
        let done = try XCTUnwrap(Timestamp.parse("2026-11-01T02:30:00Z"))
        let chicago = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        XCTAssertEqual(Wording.doneLine(completedAt: done, assignedAt: done, currentYear: 2026, timeZone: chicago),
                       "Done Oct 31 · took under a minute")
        XCTAssertEqual(Wording.doneLine(completedAt: done, assignedAt: done, currentYear: 2026, timeZone: .gmt),
                       "Done Nov 1 · took under a minute")
    }

    func testDoneLineSurvivesAMuddledOrder() throws {
        // An imported task could claim to be done before it was assigned.
        let done = try XCTUnwrap(Timestamp.parse("2026-10-31T12:00:00Z"))
        XCTAssertEqual(Wording.doneLine(completedAt: done, assignedAt: done.addingTimeInterval(day), currentYear: 2026, timeZone: .gmt),
                       "Done Oct 31 · took under a minute")
    }

    // MARK: - Headers and labels

    func testTaskSummary() {
        XCTAssertNil(Wording.taskSummary(open: 0, total: 0))
        XCTAssertEqual(Wording.taskSummary(open: 3, total: 3), "3 open")
        XCTAssertEqual(Wording.taskSummary(open: 1, total: 4), "1 open")
        XCTAssertEqual(Wording.taskSummary(open: 0, total: 4), "All done")
    }

    func testAgendaHeader() {
        let today = CalendarDay(year: 2026, month: 11, day: 1)!
        XCTAssertEqual(Wording.agendaHeader(day: today, today: today), "Today · Sunday, November 1")
        XCTAssertEqual(Wording.agendaHeader(day: today.adding(days: 4), today: today), "Thursday, November 5")
    }

    func testDayAccessibilityLabel() {
        let day = CalendarDay(year: 2026, month: 11, day: 5)!
        XCTAssertEqual(Wording.dayLabel(day, eventCount: 0), "Thursday, November 5")
        XCTAssertEqual(Wording.dayLabel(day, eventCount: 1), "Thursday, November 5, 1 event")
        XCTAssertEqual(Wording.dayLabel(day, eventCount: 2), "Thursday, November 5, 2 events")
    }

    func testImportQuestion() {
        XCTAssertEqual(Wording.importQuestion(events: 4, tasks: 9),
                       "Replace everything here with 4 events and 9 tasks from this backup?")
        XCTAssertEqual(Wording.importQuestion(events: 1, tasks: 1),
                       "Replace everything here with 1 event and 1 task from this backup?")
        XCTAssertEqual(Wording.importQuestion(events: 0, tasks: 0),
                       "Replace everything here with 0 events and 0 tasks from this backup?")
    }

    func testBackupFileName() {
        XCTAssertEqual(Wording.backupFileName(day: CalendarDay(year: 2026, month: 3, day: 7)!), "daybook-backup-2026-03-07")
    }

    // MARK: - Times

    func testTwelveHourTimes() {
        let table: [(Int, String)] = [
            (0, "12:00 AM"), (1, "12:01 AM"), (59, "12:59 AM"), (60, "1:00 AM"), (570, "9:30 AM"),
            (719, "11:59 AM"), (720, "12:00 PM"), (780, "1:00 PM"), (870, "2:30 PM"), (1_439, "11:59 PM"),
        ]
        for (minutes, expected) in table {
            XCTAssertEqual(Wording.time(minutes: minutes, uses24Hour: false), expected)
        }
    }

    func testTwentyFourHourTimes() {
        let table: [(Int, String)] = [
            (0, "00:00"), (59, "00:59"), (60, "01:00"), (570, "09:30"), (720, "12:00"), (870, "14:30"), (1_439, "23:59"),
        ]
        for (minutes, expected) in table {
            XCTAssertEqual(Wording.time(minutes: minutes, uses24Hour: true), expected)
        }
    }

    func testClockPreferenceFollowsTheLocale() {
        XCTAssertFalse(Wording.uses24Hour(locale: Locale(identifier: "en_US")))
        XCTAssertTrue(Wording.uses24Hour(locale: Locale(identifier: "en_GB")))
        XCTAssertTrue(Wording.uses24Hour(locale: Locale(identifier: "de_DE")))
        XCTAssertTrue(Wording.uses24Hour(locale: Locale(identifier: "ja_JP")))
        XCTAssertFalse(Wording.uses24Hour(locale: Locale(identifier: "zh_TW")), "12-hour, though it has no AM marker.")
    }
}
