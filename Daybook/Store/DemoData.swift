#if DEBUG
import Foundation

/// Fictional data for screenshots and reviewers. DEBUG only, and never a real name.
enum DemoData {
    /// What a normal week looks like: `-demo YES`.
    static func believable(now: Date, today: CalendarDay) -> DaybookContents {
        DaybookContents(events: [
            timed("Chemistry study group", today, 16 * 60, 17 * 60 + 30, notes: "Room 204. Bring the lab notebook."),
            timed("Dentist", today, 10 * 60 + 30, 11 * 60 + 15),
            allDay("Science fair week", from: today, to: today.adding(days: 4)),
            timed("Soccer practice", today.adding(days: 1), 15 * 60 + 30, 17 * 60),
            timed("Book club", today.adding(days: 3), 19 * 60, 20 * 60 + 30),
            timed("Late show", today.adding(days: 5), 23 * 60, 60, endDay: today.adding(days: 6)),
            allDay("Road trip", from: today.adding(days: 11), to: today.adding(days: 13)),
            timed("Haircut", today.adding(days: 8), 11 * 60, 11 * 60 + 45),
            timed("Family dinner", today.adding(days: -2), 18 * 60, 20 * 60),
            timed("Piano lesson", today.adding(days: -5), 16 * 60, 17 * 60),
        ], tasks: [
            open("Renew the library card", now, days: 64),
            open("Schedule the eye exam", now, days: 33),
            open("Fix the flat tire on the bike", now, days: 18, notes: "The patch kit is in the garage"),
            open("Write thank-you notes", now, days: 9),
            open("Finish the history essay", now, days: 3, notes: "Two pages, double spaced"),
            open("Buy stamps", now, hours: 5),
            open("Pick up the dry cleaning", now, minutes: 12),
            done("Return the library books", now, assignedDaysAgo: 4, doneDaysAgo: 1),
            done("Book the dentist", now, assignedDaysAgo: 6, doneDaysAgo: 3),
            done("Send the club newsletter", now, assignedDaysAgo: 30, doneDaysAgo: 8),
        ])
    }

    /// Real, messy data: long titles, 40 open tasks, five events on one day. `-messy YES`.
    static func messy(now: Date, today: CalendarDay) -> DaybookContents {
        let longTitle = "Call the insurance company about the replacement windshield, and ask whether the deductible changed this year"
        var tasks: [TodoTask] = [
            open(longTitle, now, days: 420, notes: "Policy number is in the glove box. They close at five on weekdays and the hold music is terrible, so call early."),
            open("写作业 ✏️ 第三章的练习题", now, days: 40),
            open("https://example.com/a/very/long/link/that/has/no/spaces/and/keeps/going/and/going/and/going", now, days: 16),
        ]
        for index in 0..<37 {
            tasks.append(open("Errand number \(index + 1)", now, hours: 37 * 24 - index * 24))
        }
        tasks.append(done(longTitle + " (the old one)", now, assignedDaysAgo: 800, doneDaysAgo: 400))
        for index in 0..<12 {
            tasks.append(done("Finished errand \(index + 1)", now, assignedDaysAgo: 20 + index, doneDaysAgo: index + 1))
        }
        return DaybookContents(events: [
            allDay("Regional science fair and the very long awards ceremony that follows it, all weekend", from: today, to: today.adding(days: 2)),
            timed("Overnight shift", today.adding(days: -1), 22 * 60, 6 * 60, endDay: today),
            timed("Orthodontist, then the pharmacy, then back to school before fifth period starts", today, 9 * 60, 10 * 60 + 15),
            timed("Lunch", today, 12 * 60, 13 * 60),
            timed("Student council", today, 15 * 60, 16 * 60),
            timed("Movie night", today, 22 * 60, 0, endDay: today.adding(days: 1)),
        ], tasks: tasks)
    }

    private static func timed(_ title: String, _ day: CalendarDay, _ start: Int, _ end: Int,
                              endDay: CalendarDay? = nil, notes: String = "") -> CalendarEvent {
        CalendarEvent(id: UUID().uuidString.lowercased(), title: title, notes: notes, allDay: false,
                      startDay: day, startMinutes: start, endDay: endDay ?? day, endMinutes: end)
    }

    private static func allDay(_ title: String, from start: CalendarDay, to end: CalendarDay) -> CalendarEvent {
        CalendarEvent(id: UUID().uuidString.lowercased(), title: title, notes: "", allDay: true,
                      startDay: start, startMinutes: nil, endDay: end, endMinutes: nil)
    }

    private static func open(_ title: String, _ now: Date, days: Int = 0, hours: Int = 0, minutes: Int = 0,
                             notes: String = "") -> TodoTask {
        let seconds = TimeInterval(days * 86_400 + hours * 3_600 + minutes * 60)
        return TodoTask(id: UUID().uuidString.lowercased(), title: title, notes: notes,
                        assignedAt: Timestamp.rounded(now.addingTimeInterval(-seconds)), completedAt: nil)
    }

    private static func done(_ title: String, _ now: Date, assignedDaysAgo: Int, doneDaysAgo: Int) -> TodoTask {
        TodoTask(id: UUID().uuidString.lowercased(), title: title, notes: "",
                 assignedAt: Timestamp.rounded(now.addingTimeInterval(-TimeInterval(assignedDaysAgo * 86_400))),
                 completedAt: Timestamp.rounded(now.addingTimeInterval(-TimeInterval(doneDaysAgo * 86_400))))
    }
}
#endif
