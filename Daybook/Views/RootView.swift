import Combine
import SwiftUI

enum AppTab: Hashable {
    case calendar, todo

    #if DEBUG
    /// `-tab calendar|todo`
    init?(argument: String) {
        switch argument {
        case "calendar": self = .calendar
        case "todo": self = .todo
        default: return nil
        }
    }
    #endif
}

/// iPhone: two tabs. iPad and other regular widths: the two screens side by side.
///
/// Switching between the two rebuilds both screens, so the sheets and alerts hang here, above the switch, and what
/// they show lives in `Presentation`. An editor stays open, with what was typed into it, when an iPad window resizes.
struct RootView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(DaybookStore.self) private var store
    @Environment(CalendarNavigator.self) private var navigator
    @Environment(Presentation.self) private var presentation

    @State private var tab = LaunchOptions.current.tab ?? .calendar

    var body: some View {
        @Bindable var presentation = presentation
        GeometryReader { proxy in
            Group {
                if sizeClass == .regular {
                    SideBySideLayout()
                } else {
                    tabs
                }
            }
            .environment(\.screenMargin, Layout.margin(windowWidth: proxy.size.width, isRegularWidth: sizeClass == .regular))
        }
        .modifier(ClockKeeper())
        .sheet(item: $presentation.eventSheet) { sheet in
            EventEditor(sheet: sheet, draft: draft(for: sheet)) { saved in
                reveal(saved)
            }
        }
        .sheet(item: $presentation.editingTask) { task in
            TaskEditor(task: task)
        }
        .modifier(BackupFlowPresenter(flow: presentation.backup))
        .alert(store.notice?.title ?? "", isPresented: noticeIsShown, presenting: store.notice) { _ in
            Button("OK") {}
        } message: { notice in
            Text(notice.message)
        }
        #if DEBUG
        .onAppear(perform: applyLaunchOptions)
        #endif
    }

    private func draft(for sheet: EventSheet) -> EventDraft {
        switch sheet {
        case .new(let day): EventDraft(newOn: day, today: store.today, minuteOfDay: store.currentMinuteOfDay)
        case .edit(let event): EventDraft(event: event)
        }
    }

    /// After saving, make sure the event is on screen, in case its dates moved it off the selected day.
    private func reveal(_ event: CalendarEvent) {
        if !event.covers(navigator.selected) {
            navigator.select(event.startDay)
        }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            NavigationStack {
                CalendarScreen(toastScope: .all)
            }
            .tabItem { Label("Calendar", systemImage: "calendar") }
            .tag(AppTab.calendar)

            NavigationStack {
                TodoScreen(toastScope: .all)
            }
            .tabItem { Label("To-Do", systemImage: "checklist") }
            .badge(store.openCount)
            .tag(AppTab.todo)
        }
    }

    private var noticeIsShown: Binding<Bool> {
        Binding(get: { store.notice != nil }, set: { if !$0 { store.notice = nil } })
    }

    #if DEBUG
    private func applyLaunchOptions() {
        let options = LaunchOptions.current
        if let day = options.day { navigator.jump(to: day) }
        switch options.sheet {
        case .newEvent:
            presentation.eventSheet = .new(navigator.selected)
        case .editEvent:
            let day = options.day ?? navigator.selected
            if let event = store.events(on: day).last ?? store.events.first { presentation.eventSheet = .edit(event) }
        case .editTask:
            presentation.editingTask = store.openTasks.first
        case nil:
            break
        }
        switch options.alert {
        case .importConfirm:
            presentation.backup.pendingImport = DaybookContents(events: store.events, tasks: store.tasks)
        case .importBad:
            presentation.backup.showsRejection = true
        case nil:
            break
        }
        if let path = options.importFile {
            presentation.backup.receive(result: .success(URL(fileURLWithPath: path)))
        }
        if let path = options.markReady {
            // Tells Tools/shot.sh the app has drawn, so a busy Mac can't produce a picture of the Home Screen.
            FileManager.default.createFile(atPath: path, contents: Data())
        }
    }
    #endif
}

/// Keeps "now" and "today" true: a steady tick for the age lines, and a refresh for everything that can make
/// the old answer wrong: returning to the foreground, midnight, a new time zone, a new 12/24-hour setting.
private struct ClockKeeper: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(DaybookStore.self) private var store
    @Environment(CalendarNavigator.self) private var navigator

    func body(content: Content) -> some View {
        content
            .task {
                // Well inside the 30 seconds the age lines promise.
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(15))
                    store.refreshClock()
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    store.refreshClock()
                    store.refreshLocale()
                }
            }
            .onChange(of: store.today) { _, day in
                navigator.dayChanged(to: day)
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                store.refreshClock()
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange).receive(on: RunLoop.main)) { _ in
                store.refreshClock()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification).receive(on: RunLoop.main)) { _ in
                store.refreshLocale()
            }
    }
}

/// The regular-width layout: Calendar on the left, To-Do on the right.
private struct SideBySideLayout: View {
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                NavigationStack {
                    CalendarScreen(toastScope: .events)
                }
                .frame(width: (proxy.size.width * 0.58).rounded())

                Rectangle()
                    .fill(Palette.hairline)
                    .frame(width: 1 / displayScale)
                    .ignoresSafeArea()

                NavigationStack {
                    TodoScreen(toastScope: .tasks, drawsOwnTitle: true)
                }
            }
        }
    }
}
