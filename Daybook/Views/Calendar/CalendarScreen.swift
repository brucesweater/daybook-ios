import SwiftUI

/// What the event sheet is showing.
enum EventSheet: Identifiable {
    case new(CalendarDay)
    case edit(CalendarEvent)

    var id: String {
        switch self {
        case .new(let day): "new-\(day.string)"
        case .edit(let event): "edit-\(event.id)"
        }
    }
}

/// The month header, the grid, and the selected day's agenda.
struct CalendarScreen: View {
    let toastScope: ToastScope

    @Environment(DaybookStore.self) private var store
    @Environment(CalendarNavigator.self) private var navigator
    @Environment(Presentation.self) private var presentation
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.screenMargin) private var margin

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(heightToWindowBottom: proxy.size.height + proxy.safeAreaInsets.bottom)
            if typeSize.isAccessibilitySize {
                // Text this big needs the room, so the grid scrolls away with the agenda instead of pinning it
                // into a slot too short to show one row.
                AgendaView(scrollsWithGrid: true, top: { monthAndGrid(metrics) }, onEdit: edit)
            } else {
                VStack(spacing: 0) {
                    monthAndGrid(metrics)
                    AgendaView(scrollsWithGrid: false, top: { EmptyView() }, onEdit: edit)
                }
            }
        }
        .background(Palette.background)
        .overlay(alignment: .bottom) { UndoToastHost(scope: toastScope) }
        .toolbar { controls }
        // The event sheet itself hangs on RootView, above the layouts. See `Presentation`.
        .sensoryFeedback(.selection, trigger: navigator.selected)
    }

    private func edit(_ event: CalendarEvent) {
        presentation.eventSheet = .edit(event)
    }

    private func monthAndGrid(_ metrics: GridMetrics) -> some View {
        VStack(spacing: 0) {
            MonthHeader(month: navigator.month)
                .padding(.horizontal, margin)
                .padding(.top, 4)
                .padding(.bottom, 10)

            WeekdayRow(firstWeekday: store.firstWeekday)
                .padding(.horizontal, GridMetrics.horizontalInset)
                .padding(.bottom, 4)

            MonthPager(metrics: metrics)

            Hairline()
                .padding(.top, 6)
        }
        // Always its full height. The title can shrink to fit a tight width, and without this a stack
        // above the agenda would take that as an offer to shrink it to save height.
        .fixedSize(horizontal: false, vertical: true)
    }

    @ToolbarContentBuilder
    private var controls: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Today") { navigator.goToToday() }
                .accessibilityIdentifier("todayButton")
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                navigator.changeMonth(by: -1)
            } label: {
                Label("Previous Month", systemImage: "chevron.left")
            }
            .accessibilityIdentifier("previousMonth")

            Button {
                navigator.changeMonth(by: 1)
            } label: {
                Label("Next Month", systemImage: "chevron.right")
            }
            .accessibilityIdentifier("nextMonth")
        }
        if #available(iOS 26, *) {
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                presentation.eventSheet = .new(navigator.selected)
            } label: {
                Label("New Event", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .tint(Palette.accentFill)
            .foregroundStyle(.white)
            .accessibilityIdentifier("newEvent")
        }
    }

}

/// **November** 2026
struct MonthHeader: View {
    let month: YearMonth

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let name = Text(verbatim: month.name).fontWeight(.bold)
        let year = Text(verbatim: String(month.year)).fontWeight(.regular).foregroundStyle(Palette.label2)
        Text("\(name) \(year)")
            .font(.largeTitle)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .contentTransition(.opacity)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: month)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(month.name) \(String(month.year))")
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("monthTitle")
    }
}

/// The weekday letters across the top. VoiceOver already hears the weekday on every day.
struct WeekdayRow: View {
    let firstWeekday: Int

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(MonthGrid.weekdayLetters(firstWeekday: firstWeekday).enumerated()), id: \.offset) { _, letter in
                Text(verbatim: letter)
                    .frame(maxWidth: .infinity)
            }
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(Palette.label2)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityHidden(true)
    }
}
