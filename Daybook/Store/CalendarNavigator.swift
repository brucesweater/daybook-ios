import Observation
import SwiftUI

/// Which month is on screen and which day is selected. Lives above the layouts, so it survives an iPad
/// window changing between one screen and two.
@Observable @MainActor
final class CalendarNavigator {
    /// The selected day. Always inside the month on screen once a page change has settled.
    private(set) var selected: CalendarDay
    private(set) var today: CalendarDay

    /// The month on screen, as a `YearMonth.index`. Bound directly to the pager's scroll position, so a
    /// swipe arrives here too.
    var page: Int {
        didSet {
            guard page != oldValue else { return }
            let month = YearMonth(index: page)
            if !month.contains(selected) {
                selected = MonthGrid.defaultSelection(in: month, today: today)
            }
        }
    }

    /// The months the pager can reach: those of `CalendarDay.editableRange`, which the editors keep to as well.
    /// A lazy stack only builds the ones near the screen.
    static let pageRange = CalendarDay.editableRange.lowerBound.yearMonth.index..<(CalendarDay.editableRange.upperBound.yearMonth.index + 1)

    var month: YearMonth { YearMonth(index: page) }

    init(today: CalendarDay) {
        self.today = today
        selected = today
        page = today.yearMonth.index
    }

    /// A day was tapped. One in an adjacent month moves there. A date past the months the pager reaches, which an
    /// event's date picker can still produce, leaves things as they are rather than parting the day from its grid.
    func select(_ day: CalendarDay) {
        guard Self.pageRange.contains(day.yearMonth.index) else { return }
        selected = day
        move(to: day.yearMonth.index)
    }

    /// The chevrons.
    func changeMonth(by delta: Int) {
        move(to: page + delta)
    }

    func goToToday() {
        selected = today
        move(to: today.yearMonth.index)
    }

    /// Shows a day without any animation. For launch and for far-away jumps.
    func jump(to day: CalendarDay) {
        guard Self.pageRange.contains(day.yearMonth.index) else { return }
        selected = day
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { page = day.yearMonth.index }
    }

    /// The local day changed. Someone looking at today keeps looking at today.
    func dayChanged(to newToday: CalendarDay) {
        let oldToday = today
        today = newToday
        if selected == oldToday {
            select(newToday)
        }
    }

    /// Slides to a neighbouring month. A far-away month cuts straight there: sliding past years of
    /// pages isn't information, and a lazy stack can't do it smoothly.
    private func move(to index: Int) {
        guard index != page, Self.pageRange.contains(index) else { return }
        if abs(index - page) == 1 {
            withMotion(.smooth(duration: 0.3)) { page = index }
        } else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { page = index }
        }
    }
}
