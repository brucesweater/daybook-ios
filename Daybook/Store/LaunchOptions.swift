import Foundation

/// Launch arguments for tests, screenshots and reviewers. The parser is compiled only in DEBUG, so a release
/// build always gets the inert defaults. Every option is documented in README.md.
struct LaunchOptions {
    enum Sheet: String { case newEvent, editEvent, editTask }
    enum Toast: String { case event, task, cleared }
    enum Alert: String { case importConfirm, importBad }

    var reset = false
    var demo = false
    var messy = false
    var tab: AppTab?
    var sheet: Sheet?
    var expandCompleted = false
    var focusAddTask = false
    var day: CalendarDay?
    var toast: Toast?
    var toastSeconds: Int?
    var settleSeconds: Int?
    var checkFirst = false
    var allDone = false
    var alert: Alert?
    var corruptStore = false
    var importFile: String?
    var markReady: String?

    static let current: LaunchOptions = {
        #if DEBUG
        return LaunchOptions(arguments: ProcessInfo.processInfo.arguments)
        #else
        return LaunchOptions()
        #endif
    }()

    private init() {}

    #if DEBUG
    /// Reads `-name value` pairs.
    init(arguments: [String]) {
        func value(_ name: String) -> String? {
            guard let index = arguments.firstIndex(of: "-\(name)"), index + 1 < arguments.count else { return nil }
            return arguments[index + 1]
        }
        func flag(_ name: String) -> Bool { value(name) == "YES" }

        reset = flag("reset")
        demo = flag("demo")
        messy = flag("messy")
        tab = value("tab").flatMap(AppTab.init(argument:))
        sheet = value("sheet").flatMap(Sheet.init(rawValue:))
        expandCompleted = flag("expandCompleted")
        focusAddTask = flag("focusAddTask")
        day = value("day").flatMap(CalendarDay.init(string:))
        toast = value("toast").flatMap(Toast.init(rawValue:))
        toastSeconds = value("toastSeconds").flatMap(Int.init)
        settleSeconds = value("settleSeconds").flatMap(Int.init)
        checkFirst = flag("checkFirst")
        allDone = flag("allDone")
        alert = value("alert").flatMap(Alert.init(rawValue:))
        corruptStore = flag("corruptStore")
        importFile = value("importFile")
        markReady = value("markReady")
    }
    #endif

    /// Makes the store for this launch. In tests the host app gets a throwaway file, so running them never
    /// touches saved data.
    @MainActor
    func makeStore() -> DaybookStore {
        #if DEBUG
        let fileURL = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
            ? DaybookStore.defaultFileURL
            : FileManager.default.temporaryDirectory.appending(path: "daybook-test-host-\(UUID().uuidString).json")
        prepareFile(at: fileURL)
        let store = DaybookStore(fileURL: fileURL,
                                 toastDuration: .seconds(toastSeconds ?? 5),
                                 settleDelay: settleSeconds.map { .seconds($0) } ?? .milliseconds(900))
        seed(store)
        return store
        #else
        return DaybookStore(fileURL: DaybookStore.defaultFileURL)
        #endif
    }

    #if DEBUG
    private func prepareFile(at fileURL: URL) {
        let manager = FileManager.default
        if reset || corruptStore {
            let folder = fileURL.deletingLastPathComponent()
            try? manager.removeItem(at: folder)
        }
        if corruptStore {
            try? manager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Data("{ this is not a Daybook file".utf8).write(to: fileURL)
        }
    }

    @MainActor
    private func seed(_ store: DaybookStore) {
        if demo || messy {
            let now = Date()
            let today = CalendarDay.containing(now)
            store.replaceAll(with: messy ? DemoData.messy(now: now, today: today) : DemoData.believable(now: now, today: today))
        }
        if allDone {
            store.openTasks.forEach { store.toggleDone(id: $0.id) }
        } else if checkFirst, let first = store.openTasks.first {
            store.toggleDone(id: first.id)
        }
        switch toast {
        case .event:
            if let first = store.events(on: day ?? store.today).first ?? store.events.first {
                store.deleteEvent(id: first.id)
            }
        case .task:
            if let first = store.openTasks.first { store.deleteTask(id: first.id) }
        case .cleared:
            store.clearCompleted()
        case nil:
            break
        }
    }
    #endif
}
