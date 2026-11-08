import SwiftUI

/// The sizes of the grid, worked out from the room the screen has.
struct GridMetrics: Equatable {
    static let horizontalInset: CGFloat = 8

    let cellHeight: CGFloat
    let discSize: CGFloat

    /// - Parameter heightToWindowBottom: From the top of the screen's content to the bottom of the window,
    ///   through any tab bar or keyboard, so neither one can resize the grid.
    init(heightToWindowBottom: CGFloat) {
        cellHeight = min(max((heightToWindowBottom * 0.0675).rounded(), 44), 60)
        discSize = cellHeight >= 56 ? 40 : min(cellHeight - 10, 36)
    }

    var gridHeight: CGFloat { cellHeight * CGFloat(MonthGrid.rows) }
}

/// The months, side by side in a paging scroll view. Pages are full-bleed so a swipe moves the whole grid.
struct MonthPager: View {
    let metrics: GridMetrics

    @Environment(CalendarNavigator.self) private var navigator
    @Environment(DaybookStore.self) private var store

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(CalendarNavigator.pageRange, id: \.self) { index in
                    MonthPage(month: YearMonth(index: index),
                              selected: navigator.selected,
                              today: navigator.today,
                              firstWeekday: store.firstWeekday,
                              events: store.events,
                              metrics: metrics,
                              isOnScreen: index == navigator.page) { day in
                        navigator.select(day)
                    }
                    .containerRelativeFrame(.horizontal)
                    // Neighbouring pages are built ahead of time. Only the month on screen is for VoiceOver.
                    .accessibilityHidden(index != navigator.page)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: pageBinding, anchor: .center)
        .frame(height: metrics.gridHeight)
    }

    /// The scroll view may report nil mid-layout. The navigator always knows a month, so it ignores that.
    private var pageBinding: Binding<Int?> {
        Binding(get: { navigator.page }, set: { value in
            if let value { navigator.page = value }
        })
    }
}

/// One month: 6 rows of 7 days.
struct MonthPage: View {
    let month: YearMonth
    let selected: CalendarDay
    let today: CalendarDay
    let firstWeekday: Int
    let events: [CalendarEvent]
    let metrics: GridMetrics
    let isOnScreen: Bool
    let onSelect: (CalendarDay) -> Void

    var body: some View {
        let cells = MonthGrid.cells(for: month, firstWeekday: firstWeekday)
        let counts = Agenda.eventCounts(from: events, in: cells[0].day...cells[cells.count - 1].day)
        VStack(spacing: 0) {
            ForEach(0..<MonthGrid.rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<MonthGrid.columns, id: \.self) { column in
                        let cell = cells[row * MonthGrid.columns + column]
                        DayCell(cell: cell,
                                isToday: cell.day == today,
                                isSelected: cell.day == selected && cell.isInMonth,
                                eventCount: counts[cell.day] ?? 0,
                                metrics: metrics,
                                identifier: isOnScreen ? "day-\(cell.day.string)" : "") {
                            onSelect(cell.day)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, GridMetrics.horizontalInset)
    }
}

/// One day: the number, its disc when selected, and one small dot when it has events.
struct DayCell: View {
    let cell: MonthGrid.Cell
    let isToday: Bool
    let isSelected: Bool
    let eventCount: Int
    let metrics: GridMetrics
    /// For UI tests. UI automation sees neighbouring pages even though VoiceOver doesn't, and the same
    /// date can sit on two of them, so only the page on screen carries identifiers.
    let identifier: String
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            // Enough air that the dot reads as the day's, not as part of the selected disc above it.
            VStack(spacing: 4) {
                ZStack {
                    Circle()
                        .fill(isToday ? Palette.accentFill : Color.primary)
                        .scaleEffect(isSelected || reduceMotion ? 1 : 0.7)
                        .opacity(isSelected ? 1 : 0)
                    Text(verbatim: String(cell.day.day))
                        .font(.body)
                        .fontWeight(isSelected || isToday ? .semibold : .regular)
                        .monospacedDigit()
                        .foregroundStyle(numberStyle)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(width: metrics.discSize, height: metrics.discSize)

                Circle()
                    .fill(Palette.label2)
                    .frame(width: 5, height: 5)
                    .opacity(eventCount > 0 ? 1 : 0)
            }
            .frame(maxWidth: .infinity, minHeight: metrics.cellHeight, maxHeight: metrics.cellHeight)
            .contentShape(.rect)
        }
        .buttonStyle(DayButtonStyle())
        .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: isSelected)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityLabel(Wording.dayLabel(cell.day, eventCount: eventCount))
        .accessibilityValue(isToday ? "Today" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    /// Adjacent-month days are quieter, in label-2. Label-3 fails 4.5:1, so it is never used for a number.
    private var numberStyle: Color {
        if isSelected { return isToday ? .white : Palette.background }
        if isToday { return Palette.accentText }
        return cell.isInMonth ? .primary : Palette.label2
    }
}

/// A day doesn't highlight on press: the disc is the feedback, and it moves as soon as the finger lifts.
private struct DayButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}
