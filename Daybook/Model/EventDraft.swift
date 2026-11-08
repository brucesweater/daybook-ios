import Foundation

/// What the event editor is working on. Holds the rules for how Starts and Ends push on each other, away
/// from the view so they can be tested.
///
/// Times are kept even while the draft is all-day, so flipping the switch off and on loses nothing.
struct EventDraft: Equatable, Sendable {
    var title: String
    var notes: String
    private(set) var allDay: Bool
    private(set) var startDay: CalendarDay
    private(set) var startMinutes: Int
    private(set) var endDay: CalendarDay
    private(set) var endMinutes: Int

    /// The days either end may move to: the days the app shows (`CalendarDay.editableRange`), widened to take in
    /// the event's own days when an imported one lies outside them. Nothing here can push past it, so an edit can
    /// never make a day the app can't show, or a year the file format can't write.
    let bounds: ClosedRange<CalendarDay>

    /// A new event on a day. On today: the next full hour for one hour, capped so it stays on that day.
    /// On any other day: 9:00 to 10:00 AM.
    init(newOn day: CalendarDay, today: CalendarDay, minuteOfDay: Int) {
        let times = Self.defaultTimes(on: day, today: today, minuteOfDay: minuteOfDay)
        title = ""
        notes = ""
        allDay = false
        startDay = day
        startMinutes = times.start
        endDay = day
        endMinutes = times.end
        bounds = Self.bounds(including: day...day)
    }

    /// An existing event. An all-day event gets ordinary times to offer if the switch is turned off.
    init(event: CalendarEvent) {
        title = event.title
        notes = event.notes
        allDay = event.allDay
        startDay = event.startDay
        startMinutes = event.startMinutes ?? 540
        endDay = event.endDay
        endMinutes = event.endMinutes ?? 600
        bounds = Self.bounds(including: event.startDay...event.endDay)
    }

    static func defaultTimes(on day: CalendarDay, today: CalendarDay, minuteOfDay: Int) -> (start: Int, end: Int) {
        guard day == today else { return (540, 600) }
        let start = min(minuteOfDay / 60 + 1, 23) * 60
        return (start, min(start + 60, 1_439))
    }

    static func bounds(including days: ClosedRange<CalendarDay>) -> ClosedRange<CalendarDay> {
        let shown = CalendarDay.editableRange
        return min(shown.lowerBound, days.lowerBound)...max(shown.upperBound, days.upperBound)
    }

    var canSave: Bool { !trimmedTitle.isEmpty }
    var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Moving Starts past Ends pushes Ends along, keeping the duration. At the edge of `bounds` the duration can't be
    /// kept, so Ends stops there.
    mutating func setStart(day: CalendarDay, minutes: Int) {
        let spanInDays = endDay.dayNumber - startDay.dayNumber
        let spanInMinutes = position(endDay, endMinutes) - position(startDay, startMinutes)
        (startDay, startMinutes) = split(clamped(position(day, minutes)))
        if allDay {
            if startDay > endDay {
                endDay = min(startDay.adding(days: spanInDays), bounds.upperBound)
            }
        } else if position(startDay, startMinutes) > position(endDay, endMinutes) {
            (endDay, endMinutes) = split(clamped(position(startDay, startMinutes) + spanInMinutes))
        }
    }

    /// Moving Ends before Starts is not allowed: it stops at Starts.
    mutating func setEnd(day: CalendarDay, minutes: Int) {
        let wanted = clamped(position(day, minutes))
        if allDay {
            endDay = max(split(wanted).0, startDay)
            return
        }
        if wanted < position(startDay, startMinutes) {
            endDay = startDay
            endMinutes = startMinutes
        } else {
            (endDay, endMinutes) = split(wanted)
        }
    }

    mutating func setAllDay(_ on: Bool) {
        allDay = on
        // While all-day, only the days moved. The kept times may no longer make sense together.
        if !on, position(endDay, endMinutes) < position(startDay, startMinutes) {
            endMinutes = min(startMinutes + 60, 1_439)
        }
    }

    func makeEvent(id: String) -> CalendarEvent {
        CalendarEvent(id: id,
                      title: trimmedTitle,
                      notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
                      allDay: allDay,
                      startDay: startDay,
                      startMinutes: allDay ? nil : startMinutes,
                      endDay: endDay,
                      endMinutes: allDay ? nil : endMinutes)
    }

    private func position(_ day: CalendarDay, _ minutes: Int) -> Int {
        day.dayNumber * 1_440 + minutes
    }

    /// A position held to the first minute of the first day of `bounds` and the last minute of its last day.
    private func clamped(_ position: Int) -> Int {
        min(max(position, self.position(bounds.lowerBound, 0)), self.position(bounds.upperBound, 1_439))
    }

    private func split(_ position: Int) -> (CalendarDay, Int) {
        let dayNumber = Int((Double(position) / 1_440).rounded(.down))
        return (CalendarDay(dayNumber: dayNumber), position - dayNumber * 1_440)
    }
}
