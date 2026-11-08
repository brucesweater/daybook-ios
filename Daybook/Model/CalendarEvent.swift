import Foundation

/// A calendar event. Events are wall-clock: 3 PM stays 3 PM in any time zone, so there is no `Date` in here.
struct CalendarEvent: Identifiable, Equatable, Sendable {
    /// Opaque. Never a `UUID`, whose parsing doesn't preserve case.
    var id: String
    var title: String
    var notes: String
    var allDay: Bool
    var startDay: CalendarDay
    /// Minutes after local midnight, 0 to 1439. Nil when all-day.
    var startMinutes: Int?
    var endDay: CalendarDay
    var endMinutes: Int?

    /// The last day this event shows on. A timed event ending exactly at midnight doesn't show on that next day.
    var effectiveEndDay: CalendarDay {
        if !allDay, endDay > startDay, endMinutes == 0 {
            return endDay.adding(days: -1)
        }
        return endDay
    }

    func covers(_ day: CalendarDay) -> Bool {
        startDay <= day && day <= effectiveEndDay
    }

    /// True when the agenda should say `All day` for this event on this day.
    func runsAllDay(on day: CalendarDay) -> Bool {
        allDay || (day != startDay && day != endDay)
    }

    /// The agenda's time line for this event on a day it covers.
    func timeLine(on day: CalendarDay, uses24Hour: Bool) -> String {
        if runsAllDay(on: day) { return "All day" }
        let start = Wording.time(minutes: startMinutes ?? 0, uses24Hour: uses24Hour)
        let end = Wording.time(minutes: endMinutes ?? 1_439, uses24Hour: uses24Hour)
        // Both of these compare with the effective end, so a party ending at midnight reads
        // `8:00 PM – 12:00 AM` on the one day it occupies.
        switch (day == startDay, day == effectiveEndDay) {
        case (true, true): return "\(start) – \(end)"
        case (true, false): return "Starts \(start)"
        default: return "Ends \(end)"
        }
    }

    /// When this event begins within a given day, for ordering the agenda.
    func startMinute(on day: CalendarDay) -> Int {
        day == startDay ? (startMinutes ?? 0) : 0
    }
}

extension CalendarEvent: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, title, notes, allDay, startDay, startMinutes, endDay, endMinutes
    }

    /// Reads and validates one event. Any violation throws, which rejects the whole file.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        startDay = try container.decode(CalendarDay.self, forKey: .startDay)
        endDay = try container.decode(CalendarDay.self, forKey: .endDay)

        let start = try container.decodeIfPresent(Int.self, forKey: .startMinutes)
        let end = try container.decodeIfPresent(Int.self, forKey: .endMinutes)
        func invalid(_ reason: String) -> DecodingError {
            .dataCorruptedError(forKey: .endDay, in: container, debugDescription: reason)
        }
        guard endDay >= startDay else { throw invalid("endDay is before startDay") }
        for minutes in [start, end] {
            if let minutes, !(0...1_439).contains(minutes) { throw invalid("minutes out of range") }
        }
        if startDay == endDay, let start, let end, end < start { throw invalid("ends before it starts") }

        // A timed event needs times to be timed. With none it is all-day, and a missing side falls
        // back to the edge of its day.
        let hasTimes = start != nil || end != nil
        allDay = try container.decodeIfPresent(Bool.self, forKey: .allDay) ?? !hasTimes
        if !hasTimes { allDay = true }
        startMinutes = allDay ? nil : (start ?? 0)
        endMinutes = allDay ? nil : (end ?? 1_439)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(notes, forKey: .notes)
        try container.encode(allDay, forKey: .allDay)
        try container.encode(startDay, forKey: .startDay)
        try container.encode(startMinutes, forKey: .startMinutes) // Writes null when all-day.
        try container.encode(endDay, forKey: .endDay)
        try container.encode(endMinutes, forKey: .endMinutes)
    }
}

/// The selected day's list, and the day-to-events index the grid draws its dots from.
enum Agenda {
    /// All-day first, then by start time, then by title. Ids break any remaining tie so the order is stable.
    static func events(on day: CalendarDay, from events: [CalendarEvent]) -> [CalendarEvent] {
        events.filter { $0.covers(day) }.sorted { a, b in
            let aAllDay = a.runsAllDay(on: day), bAllDay = b.runsAllDay(on: day)
            if aAllDay != bAllDay { return aAllDay }
            if !aAllDay {
                let aStart = a.startMinute(on: day), bStart = b.startMinute(on: day)
                if aStart != bStart { return aStart < bStart }
            }
            switch compareTitles(a.title, b.title) {
            case .orderedAscending: return true
            case .orderedDescending: return false
            case .orderedSame: return a.id < b.id
            }
        }
    }

    /// English collation that ignores case, accents and width and reads numbers as numbers: `Item 9` before `Item 10`,
    /// `Apple` and `ápple` a tie. The website's `Intl.Collator('en', { sensitivity: 'base', numeric: true })` sorts the
    /// same way, and neither follows the device's language, so a day's agenda reads in the same order in both.
    static func compareTitles(_ a: String, _ b: String) -> ComparisonResult {
        a.compare(b, options: [.caseInsensitive, .diacriticInsensitive, .numeric, .widthInsensitive], range: nil, locale: english)
    }

    private static let english = Locale(identifier: "en")

    /// How many events cover each day in a range. Days with no event are absent.
    static func eventCounts(from events: [CalendarEvent], in range: ClosedRange<CalendarDay>) -> [CalendarDay: Int] {
        var counts: [CalendarDay: Int] = [:]
        let lower = range.lowerBound.dayNumber, upper = range.upperBound.dayNumber
        for event in events {
            let first = max(event.startDay.dayNumber, lower)
            let last = min(event.effectiveEndDay.dayNumber, upper)
            guard first <= last else { continue }
            for number in first...last {
                counts[CalendarDay(dayNumber: number), default: 0] += 1
            }
        }
        return counts
    }
}
