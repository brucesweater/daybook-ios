import Foundation

/// The month grid: always 7 columns by 6 rows, so the layout never jumps between months.
enum MonthGrid {
    static let columns = 7
    static let rows = 6
    static let cellCount = columns * rows

    struct Cell: Hashable, Sendable {
        let day: CalendarDay
        let isInMonth: Bool
    }

    /// 42 consecutive days starting on the week containing the 1st.
    /// `firstWeekday` follows `Calendar.firstWeekday`: 1 is Sunday, 2 is Monday.
    static func cells(for month: YearMonth, firstWeekday: Int) -> [Cell] {
        let first = month.firstDay
        let leading = (first.weekday - firstWeekday + 7) % 7
        let start = first.dayNumber - leading
        return (0..<cellCount).map { offset in
            let day = CalendarDay(dayNumber: start + offset)
            return Cell(day: day, isInMonth: month.contains(day))
        }
    }

    /// Weekday letters across the top, rotated to the locale's first day of the week.
    static func weekdayLetters(firstWeekday: Int) -> [String] {
        let letters = ["S", "M", "T", "W", "T", "F", "S"]
        return (0..<columns).map { letters[(firstWeekday - 1 + $0) % columns] }
    }

    /// The day to select after moving to a month: today if the month contains it, otherwise the 1st.
    static func defaultSelection(in month: YearMonth, today: CalendarDay) -> CalendarDay {
        month.contains(today) ? today : month.firstDay
    }
}
