import Foundation

/// How stale an open task is. Drives the colour and weight of its age line.
enum AgeTier: Equatable, Sendable {
    case fresh // under 7 days
    case warm  // 7 to 29 days
    case old   // 30 days or more

    init(elapsed: TimeInterval) {
        let days = Wording.wholeSeconds(elapsed) / 86_400
        switch days {
        case ..<7: self = .fresh
        case ..<30: self = .warm
        default: self = .old
        }
    }
}

/// Every sentence the app builds from data. Pure functions, because this wording is the contract with the
/// website and each boundary is tested.
///
/// Month and weekday names are fixed English tables rather than formatter output: the app ships in English
/// only, and a table can't turn 2026 into 2569 on a device set to the Buddhist calendar.
enum Wording {
    static let monthNames = ["January", "February", "March", "April", "May", "June", "July",
                             "August", "September", "October", "November", "December"]
    static let shortMonthNames = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    static let weekdayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    /// Elapsed seconds, floored and never negative.
    static func wholeSeconds(_ elapsed: TimeInterval) -> Int {
        Int(max(0, elapsed).rounded(.down))
    }

    /// The age line of an open task.
    static func age(elapsed: TimeInterval) -> String {
        guard let span = span(elapsed) else { return "Assigned just now" }
        return "Assigned \(span) ago"
    }

    /// How long a completed task took.
    static func duration(elapsed: TimeInterval) -> String {
        span(elapsed) ?? "under a minute"
    }

    /// The shared rounding table. Returns nil for under a minute, the one row that has different wording.
    private static func span(_ elapsed: TimeInterval) -> String? {
        let seconds = wholeSeconds(elapsed)
        let days = seconds / 86_400
        switch seconds {
        case ..<60: return nil
        case ..<3_600: return counted(seconds / 60, "minute")
        case ..<86_400: return counted(seconds / 3_600, "hour")
        default: break
        }
        switch days {
        case ..<14: return counted(days, "day")
        case ..<60: return counted(days / 7, "week")
        case ..<365: return counted(days / 30, "month")
        default: return counted(days / 365, "year")
        }
    }

    private static func counted(_ value: Int, _ unit: String) -> String {
        "\(value) \(unit)\(value == 1 ? "" : "s")"
    }

    /// `Done Oct 31 · took 3 days`, with the year only if it isn't the current one.
    static func doneLine(completedAt: Date, assignedAt: Date, currentYear: Int,
                         timeZone: TimeZone = .autoupdatingCurrent) -> String {
        let day = CalendarDay.containing(completedAt, timeZone: timeZone)
        let date = "\(shortMonthNames[day.month - 1]) \(day.day)" + (day.year == currentYear ? "" : ", \(day.year)")
        return "Done \(date) · took \(duration(elapsed: completedAt.timeIntervalSince(assignedAt)))"
    }

    /// `3 open`, or `All done` when tasks exist and none are open. Nil when there are no tasks at all.
    static func taskSummary(open: Int, total: Int) -> String? {
        guard total > 0 else { return nil }
        return open > 0 ? "\(open) open" : "All done"
    }

    /// `Sunday, November 1`
    static func longDate(_ day: CalendarDay) -> String {
        "\(weekdayNames[day.weekday - 1]), \(monthNames[day.month - 1]) \(day.day)"
    }

    /// `Today · Sunday, November 1` when it is today, otherwise `Sunday, November 1`.
    static func agendaHeader(day: CalendarDay, today: CalendarDay) -> String {
        day == today ? "Today · \(longDate(day))" : longDate(day)
    }

    /// The VoiceOver label of a grid day: `Thursday, November 5, 2 events`.
    static func dayLabel(_ day: CalendarDay, eventCount: Int) -> String {
        switch eventCount {
        case 0: longDate(day)
        default: "\(longDate(day)), \(counted(eventCount, "event"))"
        }
    }

    /// `2:00 PM` or `14:00`. Built from minutes alone, so no daylight-saving rule can shift the label.
    static func time(minutes: Int, uses24Hour: Bool) -> String {
        let hour = minutes / 60
        let minute = minutes % 60
        let paddedMinute = minute < 10 ? "0\(minute)" : "\(minute)"
        if uses24Hour {
            return "\(hour < 10 ? "0\(hour)" : "\(hour)"):\(paddedMinute)"
        }
        let twelve = hour % 12 == 0 ? 12 : hour % 12
        return "\(twelve):\(paddedMinute) \(hour < 12 ? "AM" : "PM")"
    }

    /// Whether the user's locale and settings want a 24-hour clock.
    ///
    /// Asks which hour symbol the locale uses, not whether it has an AM marker: some 12-hour locales mark the
    /// time of day another way (zh_TW writes `Bh時`). Quoted words such as `'Uhr'` aren't symbols, so they go first.
    static func uses24Hour(locale: Locale = .autoupdatingCurrent) -> Bool {
        let format = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? ""
        let symbols = format.split(separator: "'", omittingEmptySubsequences: false)
            .enumerated()
            .filter { $0.offset.isMultiple(of: 2) }
            .map(\.element)
            .joined()
        return symbols.contains("H") || symbols.contains("k")
    }

    /// `4 events and 9 tasks`, as used by the import confirmation.
    static func importSummary(events: Int, tasks: Int) -> String {
        "\(counted(events, "event")) and \(counted(tasks, "task"))"
    }

    /// `Replace everything here with 4 events and 9 tasks from this backup?`
    static func importQuestion(events: Int, tasks: Int) -> String {
        "Replace everything here with \(importSummary(events: events, tasks: tasks)) from this backup?"
    }

    static let invalidBackupMessage = "This file isn’t a Daybook backup."

    /// `daybook-backup-YYYY-MM-DD`, without the extension.
    static func backupFileName(day: CalendarDay) -> String {
        "daybook-backup-\(day.string)"
    }
}
