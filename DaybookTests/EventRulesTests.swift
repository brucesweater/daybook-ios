import XCTest
@testable import Daybook

private func day(_ text: String) -> CalendarDay { CalendarDay(string: text)! }

private func timed(_ start: String, _ startMinutes: Int, _ end: String, _ endMinutes: Int, title: String = "Event", id: String? = nil) -> CalendarEvent {
    CalendarEvent(id: id ?? title, title: title, notes: "", allDay: false,
                  startDay: day(start), startMinutes: startMinutes, endDay: day(end), endMinutes: endMinutes)
}

private func allDay(_ start: String, _ end: String, title: String = "Event", id: String? = nil) -> CalendarEvent {
    CalendarEvent(id: id ?? title, title: title, notes: "", allDay: true,
                  startDay: day(start), startMinutes: nil, endDay: day(end), endMinutes: nil)
}

final class EventRulesTests: XCTestCase {
    // MARK: - Covering a day

    func testSingleDayEventCoversOnlyThatDay() {
        let event = timed("2026-11-05", 870, "2026-11-05", 930)
        XCTAssertFalse(event.covers(day("2026-11-04")))
        XCTAssertTrue(event.covers(day("2026-11-05")))
        XCTAssertFalse(event.covers(day("2026-11-06")))
    }

    func testMultiDayEventCoversEveryDay() {
        let event = allDay("2026-11-27", "2026-12-02")
        XCTAssertFalse(event.covers(day("2026-11-26")))
        for text in ["2026-11-27", "2026-11-30", "2026-12-01", "2026-12-02"] {
            XCTAssertTrue(event.covers(day(text)), text)
        }
        XCTAssertFalse(event.covers(day("2026-12-03")))
    }

    func testEventEndingExactlyAtMidnightDoesNotShowOnTheNextDay() {
        let party = timed("2026-12-31", 1_200, "2027-01-01", 0)
        XCTAssertEqual(party.effectiveEndDay, day("2026-12-31"))
        XCTAssertTrue(party.covers(day("2026-12-31")))
        XCTAssertFalse(party.covers(day("2027-01-01")))
    }

    func testEventEndingOneMinuteAfterMidnightDoesShowOnTheNextDay() {
        let event = timed("2026-12-31", 1_200, "2027-01-01", 1)
        XCTAssertEqual(event.effectiveEndDay, day("2027-01-01"))
        XCTAssertTrue(event.covers(day("2027-01-01")))
    }

    func testMidnightRuleIsForTimedMultiDayEventsOnly() {
        // Same day, minutes both zero: it still shows.
        let instant = timed("2026-11-05", 0, "2026-11-05", 0)
        XCTAssertEqual(instant.effectiveEndDay, day("2026-11-05"))
        XCTAssertTrue(instant.covers(day("2026-11-05")))

        // An all-day event has no minutes for the rule to look at.
        let trip = allDay("2026-11-05", "2026-11-06")
        XCTAssertEqual(trip.effectiveEndDay, day("2026-11-06"))
        XCTAssertTrue(trip.covers(day("2026-11-06")))
    }

    func testLongEventEndingAtMidnight() {
        let event = timed("2026-11-01", 1_320, "2026-11-03", 0)
        XCTAssertEqual(event.effectiveEndDay, day("2026-11-02"))
        XCTAssertTrue(event.covers(day("2026-11-01")))
        XCTAssertTrue(event.covers(day("2026-11-02")))
        XCTAssertFalse(event.covers(day("2026-11-03")))
    }

    // MARK: - Time lines

    func testTimeLineOfAnAllDayEvent() {
        let event = allDay("2026-11-27", "2026-12-02")
        for text in ["2026-11-27", "2026-11-29", "2026-12-02"] {
            XCTAssertEqual(event.timeLine(on: day(text), uses24Hour: false), "All day")
        }
    }

    func testTimeLineOfASameDayEvent() {
        let event = timed("2026-11-05", 840, "2026-11-05", 900)
        XCTAssertEqual(event.timeLine(on: day("2026-11-05"), uses24Hour: false), "2:00 PM – 3:00 PM")
        XCTAssertEqual(event.timeLine(on: day("2026-11-05"), uses24Hour: true), "14:00 – 15:00")
    }

    func testTimeLineOfAMultiDayEvent() {
        let event = timed("2026-11-13", 1_380, "2026-11-16", 60)
        XCTAssertEqual(event.timeLine(on: day("2026-11-13"), uses24Hour: false), "Starts 11:00 PM")
        XCTAssertEqual(event.timeLine(on: day("2026-11-14"), uses24Hour: false), "All day")
        XCTAssertEqual(event.timeLine(on: day("2026-11-15"), uses24Hour: false), "All day")
        XCTAssertEqual(event.timeLine(on: day("2026-11-16"), uses24Hour: false), "Ends 1:00 AM")
        XCTAssertEqual(event.timeLine(on: day("2026-11-13"), uses24Hour: true), "Starts 23:00")
        XCTAssertEqual(event.timeLine(on: day("2026-11-16"), uses24Hour: true), "Ends 01:00")
    }

    func testTimeLineOfAnEventCrossingOneMidnight() {
        let event = timed("2026-11-13", 1_380, "2026-11-14", 60)
        XCTAssertEqual(event.timeLine(on: day("2026-11-13"), uses24Hour: false), "Starts 11:00 PM")
        XCTAssertEqual(event.timeLine(on: day("2026-11-14"), uses24Hour: false), "Ends 1:00 AM")
    }

    func testTimeLineOfAPartyEndingAtMidnight() {
        // It occupies one day, so it reads as one range.
        let party = timed("2026-12-31", 1_200, "2027-01-01", 0)
        XCTAssertEqual(party.timeLine(on: day("2026-12-31"), uses24Hour: false), "8:00 PM – 12:00 AM")
    }

    func testTimeLineOfALongEventEndingAtMidnight() {
        // The final covered day runs right through to its end, so that day is all day.
        let event = timed("2026-11-01", 1_320, "2026-11-03", 0)
        XCTAssertEqual(event.timeLine(on: day("2026-11-01"), uses24Hour: false), "Starts 10:00 PM")
        XCTAssertEqual(event.timeLine(on: day("2026-11-02"), uses24Hour: false), "All day")
    }

    func testTimeLineCannotShiftOnADaylightSavingDay() {
        // 1:30 AM exists twice on this day in Chicago, and 2:30 AM doesn't exist on the other.
        XCTAssertEqual(timed("2026-11-01", 90, "2026-11-01", 150).timeLine(on: day("2026-11-01"), uses24Hour: false), "1:30 AM – 2:30 AM")
        XCTAssertEqual(timed("2027-03-14", 150, "2027-03-14", 210).timeLine(on: day("2027-03-14"), uses24Hour: false), "2:30 AM – 3:30 AM")
    }

    // MARK: - Agenda order

    func testAgendaOrder() {
        let target = "2026-11-05"
        let events = [
            timed(target, 600, target, 660, title: "Zebra"),
            timed(target, 840, target, 900, title: "Afternoon"),
            allDay(target, target, title: "Zulu all-day"),
            timed(target, 600, target, 660, title: "Apple"),
            allDay("2026-11-03", "2026-11-09", title: "Alpha all-day"),
            timed(target, 60, target, 120, title: "Early"),
            timed("2026-11-06", 0, "2026-11-06", 60, title: "Other day"),
        ]
        XCTAssertEqual(Agenda.events(on: day(target), from: events).map(\.title),
                       ["Alpha all-day", "Zulu all-day", "Early", "Apple", "Zebra", "Afternoon"])
    }

    func testAgendaOrdersMultiDayEventsByHowTheyShowThatDay() {
        let target = day("2026-11-05")
        let events = [
            timed("2026-11-05", 540, "2026-11-05", 600, title: "Morning"),
            timed("2026-11-04", 1_380, "2026-11-05", 480, title: "Ends this morning"),
            timed("2026-11-04", 600, "2026-11-06", 600, title: "Runs through"),
            timed("2026-11-05", 1_380, "2026-11-06", 60, title: "Starts tonight"),
        ]
        // `All day` lines belong with all-day. A last day began at midnight, so it comes first among the times.
        XCTAssertEqual(Agenda.events(on: target, from: events).map(\.title),
                       ["Runs through", "Ends this morning", "Morning", "Starts tonight"])
    }

    func testAgendaIsStableOnIdenticalEvents() {
        let target = "2026-11-05"
        let events = [
            timed(target, 600, target, 660, title: "Same", id: "b"),
            timed(target, 600, target, 660, title: "Same", id: "a"),
        ]
        XCTAssertEqual(Agenda.events(on: day(target), from: events).map(\.id), ["a", "b"])
    }

    func testAgendaIsEmptyWhenNothingCovers() {
        XCTAssertEqual(Agenda.events(on: day("2026-11-05"), from: [timed("2026-11-06", 0, "2026-11-06", 60)]), [])
    }

    // MARK: - Dots

    func testEventCountsDriveTheDots() {
        let events = [
            timed("2026-11-05", 600, "2026-11-05", 660, title: "One"),
            timed("2026-11-05", 700, "2026-11-05", 760, title: "Two"),
            allDay("2026-11-28", "2026-12-03", title: "Trip"),
            timed("2026-11-14", 1_200, "2026-11-15", 0, title: "Party"),
            allDay("2026-10-01", "2026-10-02", title: "Out of range"),
        ]
        let range = day("2026-11-01")...day("2026-11-30")
        let counts = Agenda.eventCounts(from: events, in: range)
        XCTAssertEqual(counts[day("2026-11-05")], 2)
        XCTAssertEqual(counts[day("2026-11-28")], 1)
        XCTAssertEqual(counts[day("2026-11-30")], 1)
        XCTAssertNil(counts[day("2026-12-01")], "Past the end of the range.")
        XCTAssertEqual(counts[day("2026-11-14")], 1)
        XCTAssertNil(counts[day("2026-11-15")], "The midnight rule applies to dots too.")
        XCTAssertEqual(counts.count, 5, "Nov 5, Nov 14, and Nov 28, 29, 30.")
    }
}

final class EventDraftTests: XCTestCase {
    private let today = day("2026-11-01")

    // MARK: - Default times

    func testNewEventOnAnotherDayIsNineToTen() {
        let draft = EventDraft(newOn: day("2026-11-05"), today: today, minuteOfDay: 14 * 60 + 20)
        XCTAssertEqual(draft.startDay, day("2026-11-05"))
        XCTAssertEqual(draft.endDay, day("2026-11-05"))
        XCTAssertEqual(draft.startMinutes, 540)
        XCTAssertEqual(draft.endMinutes, 600)
        XCTAssertFalse(draft.allDay)
    }

    func testNewEventTodayIsTheNextFullHourForOneHour() {
        let table: [(Int, Int, Int)] = [
            (0, 60, 120),
            (14 * 60, 15 * 60, 16 * 60),
            (14 * 60 + 20, 15 * 60, 16 * 60),
            (14 * 60 + 59, 15 * 60, 16 * 60),
            (21 * 60 + 59, 22 * 60, 23 * 60),
            (22 * 60, 23 * 60, 1_439),
            (22 * 60 + 30, 23 * 60, 1_439),
            (23 * 60 + 20, 23 * 60, 1_439),
            (1_439, 23 * 60, 1_439),
        ]
        for (now, start, end) in table {
            let draft = EventDraft(newOn: today, today: today, minuteOfDay: now)
            XCTAssertEqual(draft.startMinutes, start, "at minute \(now)")
            XCTAssertEqual(draft.endMinutes, end, "at minute \(now)")
            XCTAssertEqual(draft.endDay, today, "It stays on that day.")
        }
    }

    // MARK: - Starts and Ends

    func testMovingStartsPastEndsPushesEndsAlongKeepingTheDuration() {
        var draft = EventDraft(newOn: day("2026-11-05"), today: today, minuteOfDay: 0) // 9:00–10:00
        draft.setStart(day: day("2026-11-05"), minutes: 11 * 60)
        XCTAssertEqual(draft.endDay, day("2026-11-05"))
        XCTAssertEqual(draft.endMinutes, 12 * 60)

        draft.setStart(day: day("2026-11-08"), minutes: 11 * 60)
        XCTAssertEqual(draft.endDay, day("2026-11-08"))
        XCTAssertEqual(draft.endMinutes, 12 * 60)
    }

    func testPushingEndsAcrossMidnight() {
        var draft = EventDraft(newOn: day("2026-11-05"), today: today, minuteOfDay: 0) // 9:00–10:00
        draft.setStart(day: day("2026-11-05"), minutes: 23 * 60 + 30)
        XCTAssertEqual(draft.endDay, day("2026-11-06"))
        XCTAssertEqual(draft.endMinutes, 30)
    }

    func testPushingEndsAcrossAFallBackDayKeepsTheWallClockDuration() {
        var draft = EventDraft(newOn: day("2026-10-31"), today: today, minuteOfDay: 0) // 9:00–10:00
        draft.setStart(day: day("2026-11-01"), minutes: 60)
        XCTAssertEqual(draft.endDay, day("2026-11-01"))
        XCTAssertEqual(draft.endMinutes, 120, "One wall-clock hour, even on the day with two 1 AMs.")
    }

    func testPushingEndsAcrossASpringForwardDayKeepsTheWallClockDuration() {
        var draft = EventDraft(event: timed("2027-03-13", 23 * 60, "2027-03-14", 60)) // 11 PM to 1 AM
        draft.setStart(day: day("2027-03-14"), minutes: 90)
        XCTAssertEqual(draft.endDay, day("2027-03-14"))
        XCTAssertEqual(draft.endMinutes, 3 * 60 + 30, "Two wall-clock hours, on the night 2:30 AM doesn't exist.")
    }

    func testMovingStartsWithoutPassingEndsLeavesEndsAlone() {
        var draft = EventDraft(newOn: day("2026-11-05"), today: today, minuteOfDay: 0) // 9:00–10:00
        draft.setStart(day: day("2026-11-05"), minutes: 9 * 60 + 30)
        XCTAssertEqual(draft.endMinutes, 600)
        draft.setStart(day: day("2026-11-03"), minutes: 480)
        XCTAssertEqual(draft.endDay, day("2026-11-05"))
        XCTAssertEqual(draft.endMinutes, 600)
    }

    func testEndsCannotMoveBeforeStarts() {
        var draft = EventDraft(newOn: day("2026-11-05"), today: today, minuteOfDay: 0) // 9:00–10:00
        draft.setEnd(day: day("2026-11-05"), minutes: 8 * 60)
        XCTAssertEqual(draft.endDay, day("2026-11-05"))
        XCTAssertEqual(draft.endMinutes, 540, "It stops at Starts.")
        draft.setEnd(day: day("2026-11-01"), minutes: 800)
        XCTAssertEqual(draft.endDay, day("2026-11-05"))
        XCTAssertEqual(draft.endMinutes, 540)
        draft.setEnd(day: day("2026-11-07"), minutes: 30)
        XCTAssertEqual(draft.endDay, day("2026-11-07"))
        XCTAssertEqual(draft.endMinutes, 30, "A later day may end at an earlier clock time.")
    }

    func testAllDayComparesWholeDays() {
        var draft = EventDraft(newOn: day("2026-11-05"), today: today, minuteOfDay: 0)
        draft.setAllDay(true)
        draft.setEnd(day: day("2026-11-07"), minutes: draft.endMinutes)
        XCTAssertEqual(draft.endDay, day("2026-11-07"))

        // Three days long, pushed along whole.
        draft.setStart(day: day("2026-11-20"), minutes: draft.startMinutes)
        XCTAssertEqual(draft.endDay, day("2026-11-22"))

        draft.setEnd(day: day("2026-11-01"), minutes: draft.endMinutes)
        XCTAssertEqual(draft.endDay, day("2026-11-20"), "Stops at Starts.")
    }

    func testAllDayKeepsTheTimesForLater() {
        var draft = EventDraft(newOn: day("2026-11-05"), today: today, minuteOfDay: 0)
        draft.setStart(day: day("2026-11-05"), minutes: 800)
        draft.setEnd(day: day("2026-11-05"), minutes: 860)
        draft.setAllDay(true)
        XCTAssertNil(draft.makeEvent(id: "x").startMinutes)
        XCTAssertNil(draft.makeEvent(id: "x").endMinutes)
        draft.setAllDay(false)
        XCTAssertEqual(draft.makeEvent(id: "x").startMinutes, 800)
        XCTAssertEqual(draft.makeEvent(id: "x").endMinutes, 860)
    }

    func testTurningAllDayOffNeverLeavesEndsBeforeStarts() {
        var draft = EventDraft(event: timed("2026-11-01", 22 * 60, "2026-11-02", 60))
        draft.setAllDay(true)
        draft.setEnd(day: day("2026-11-01"), minutes: draft.endMinutes)
        draft.setAllDay(false)
        let event = draft.makeEvent(id: "x")
        XCTAssertEqual(event.endDay, event.startDay)
        XCTAssertGreaterThanOrEqual(event.endMinutes ?? -1, event.startMinutes ?? 0)
        XCTAssertEqual(event.endMinutes, 23 * 60)
    }

    // MARK: - Saving

    func testBlankTitleCannotBeSaved() {
        var draft = EventDraft(newOn: today, today: today, minuteOfDay: 0)
        XCTAssertFalse(draft.canSave)
        draft.title = "   \n\t "
        XCTAssertFalse(draft.canSave)
        draft.title = " Dentist "
        XCTAssertTrue(draft.canSave)
        XCTAssertEqual(draft.makeEvent(id: "x").title, "Dentist")
    }

    func testExistingEventRoundTripsThroughTheDraft() {
        var original = timed("2026-11-13", 1_380, "2026-11-14", 60)
        original.notes = "Row F"
        XCTAssertEqual(EventDraft(event: original).makeEvent(id: original.id), original)

        let trip = allDay("2026-11-27", "2026-12-02")
        XCTAssertEqual(EventDraft(event: trip).makeEvent(id: trip.id), trip)
    }

    func testAllDayEventOffersOrdinaryTimesWhenTurnedOff() {
        var draft = EventDraft(event: allDay("2026-11-27", "2026-11-27"))
        draft.setAllDay(false)
        let event = draft.makeEvent(id: "x")
        XCTAssertEqual(event.startMinutes, 540)
        XCTAssertEqual(event.endMinutes, 600)
    }

    // MARK: - Limits (review L1)

    /// Pushing Ends stops at the last minute of the last day the app shows. Before, Starts at 11:30 PM on a last
    /// day pushed Ends into the next year, and on 9999-12-31 into year 10000, which the format can't write.
    func testEditsStayWithinTheDaysTheAppShows() {
        var draft = EventDraft(newOn: day("2199-12-31"), today: today, minuteOfDay: 0) // 9:00–10:00
        draft.setStart(day: day("2199-12-31"), minutes: 23 * 60 + 30)
        XCTAssertEqual(draft.endDay, day("2199-12-31"))
        XCTAssertEqual(draft.endMinutes, 1_439, "The hour can't be kept, so Ends stops at the edge.")

        draft.setEnd(day: day("2200-01-03"), minutes: 600)
        XCTAssertEqual(draft.endDay, day("2199-12-31"))
        XCTAssertEqual(draft.endMinutes, 1_439)

        draft.setStart(day: day("1899-12-31"), minutes: 600)
        XCTAssertEqual(draft.startDay, day("1900-01-01"))
        XCTAssertEqual(draft.startMinutes, 0)
    }

    /// An imported event beyond those days can still be edited, and then writes and reads back.
    func testAnImportedEventAtTheFormatsEdgeCanBeEditedAndStillReadsBack() throws {
        var draft = EventDraft(event: timed("9999-12-31", 22 * 60, "9999-12-31", 23 * 60))
        draft.setStart(day: day("9999-12-31"), minutes: 23 * 60 + 30)
        let event = draft.makeEvent(id: "edge")
        XCTAssertEqual(event.endDay, day("9999-12-31"))
        XCTAssertEqual(event.endMinutes, 1_439)
        let data = try DaybookFile.encode(DaybookContents(events: [event], tasks: []), exportedAt: Date(timeIntervalSince1970: 0))
        XCTAssertEqual(try DaybookFile.decode(data).events, [event])

        // Out there, the event's own days are the edge: it can be edited, not moved further out.
        var farTrip = EventDraft(event: allDay("9999-12-29", "9999-12-30"))
        farTrip.setStart(day: day("9999-12-31"), minutes: 0)
        XCTAssertEqual(farTrip.startDay, day("9999-12-30"))
        XCTAssertEqual(farTrip.endDay, day("9999-12-30"))

        var trip = EventDraft(event: allDay("2199-12-29", "2199-12-30"))
        trip.setStart(day: day("2199-12-31"), minutes: 0)
        XCTAssertEqual(trip.endDay, day("2199-12-31"), "An all-day push stops at the last day too.")
    }
}
