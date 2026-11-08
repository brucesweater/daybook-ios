import Foundation
import Observation
import OSLog
import SwiftUI
import UIKit

/// The floating capsule offering to undo a delete. A new toast replaces the old one.
struct UndoToast: Identifiable, Equatable, Sendable {
    enum Kind: Sendable {
        case eventDeleted, taskDeleted, completedCleared

        var message: String {
            switch self {
            case .eventDeleted: "Event deleted"
            case .taskDeleted: "Task deleted"
            case .completedCleared: "Completed tasks cleared"
            }
        }

        var isAboutEvents: Bool { self == .eventDeleted }
    }

    let id = UUID()
    let kind: Kind
}

/// A one-time message about the store itself.
///
/// None of them names a file: the app's own folder can't be opened from Files, so a file name would only be jargon.
/// The name actually used goes to the log instead.
struct StoreNotice: Identifiable, Equatable, Sendable {
    let id = UUID()
    let title: String
    let message: String

    static let corruptStore = StoreNotice(
        title: "Daybook couldn’t read its saved data",
        message: "A copy of it was kept, and Daybook started empty.")
    /// The damaged file couldn't be moved aside, so it stays where it is and saving is off: a save would destroy it.
    static let corruptStoreUntouched = StoreNotice(
        title: "Daybook couldn’t read its saved data",
        message: "The file was left as it was, and Daybook started empty. Changes you make now can’t be saved.")
    static let saveFailed = StoreNotice(
        title: "Daybook couldn’t save",
        message: "Your latest change may be lost when the app closes. Check that this device has free space.")
}

/// All the data, and every change to it. Every change saves immediately.
@Observable @MainActor
final class DaybookStore {
    private(set) var events: [CalendarEvent] = []
    private(set) var tasks: [TodoTask] = []

    /// Ticks at least every 30 seconds while the app is open. Age lines read this.
    private(set) var now: Date
    /// Changes only when the local calendar day does.
    private(set) var today: CalendarDay
    private(set) var uses24Hour: Bool
    private(set) var firstWeekday: Int

    /// Checked off a moment ago: `completedAt` is set, but the row stays in place until it settles.
    private(set) var settling: Set<String> = []
    /// Goes up with each check-off. Drives the success haptic.
    private(set) var checkOffCount = 0
    /// The most recently added task, so the list can scroll to it.
    private(set) var lastAddedTaskID: String?

    private(set) var toast: UndoToast?
    var notice: StoreNotice?

    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private let clock: @MainActor () -> Date
    @ObservationIgnored private let timeZone: TimeZone
    @ObservationIgnored private let toastDuration: Duration
    @ObservationIgnored private let settleDelay: Duration
    @ObservationIgnored private let screenReaderIsRunning: @MainActor () -> Bool

    @ObservationIgnored private var undo: UndoRecord?
    @ObservationIgnored private var toastTimer: Task<Void, Never>?
    @ObservationIgnored private var settleTimers: [String: Task<Void, Never>] = [:]
    /// Set when a damaged file couldn't be moved aside. Saving would then destroy it, so saving stops.
    @ObservationIgnored private var savingIsBlocked = false
    @ObservationIgnored private var lastSaveFailed = false

    private enum UndoRecord {
        case events([(index: Int, event: CalendarEvent)])
        case tasks([(index: Int, task: TodoTask)])
    }

    static var defaultFileURL: URL {
        URL.applicationSupportDirectory.appending(path: "Daybook/daybook.json")
    }

    /// A toast lasts `toastDuration`, or three times as long and at least `voiceOverToastMinimum` while VoiceOver is
    /// running: hearing "Task deleted" and then finding Undo takes longer than seeing it.
    static let voiceOverToastMinimum: Duration = .seconds(15)

    init(fileURL: URL,
         clock: @escaping @MainActor () -> Date = { Date() },
         timeZone: TimeZone = .autoupdatingCurrent,
         toastDuration: Duration = .seconds(5),
         settleDelay: Duration = .milliseconds(900),
         screenReaderIsRunning: @escaping @MainActor () -> Bool = { UIAccessibility.isVoiceOverRunning }) {
        self.fileURL = fileURL
        self.clock = clock
        self.timeZone = timeZone
        self.toastDuration = toastDuration
        self.settleDelay = settleDelay
        self.screenReaderIsRunning = screenReaderIsRunning
        let instant = clock()
        now = instant
        today = CalendarDay.containing(instant, timeZone: timeZone)
        uses24Hour = Wording.uses24Hour()
        firstWeekday = Calendar.autoupdatingCurrent.firstWeekday
        load()
    }

    // MARK: - Reading

    /// Oldest first, so what has waited longest stays on top. New tasks land at the bottom.
    var openTasks: [TodoTask] {
        tasks.filter { !$0.isCompleted || settling.contains($0.id) }
            .sorted { $0.assignedAt < $1.assignedAt }
    }

    /// Newest-done first. A task still settling isn't here yet.
    var completedTasks: [TodoTask] {
        tasks.filter { $0.isCompleted && !settling.contains($0.id) }
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }

    var openCount: Int { tasks.count { !$0.isCompleted } }

    func events(on day: CalendarDay) -> [CalendarEvent] {
        Agenda.events(on: day, from: events)
    }

    /// The current instant at file precision, for anything being recorded.
    private func currentInstant() -> Date {
        Timestamp.rounded(clock())
    }

    // MARK: - The clock

    /// Call on the timer, on returning to the foreground, at midnight and on a time zone change.
    func refreshClock() {
        let instant = clock()
        now = instant
        let day = CalendarDay.containing(instant, timeZone: timeZone)
        if day != today { today = day }
    }

    /// The user changed their 12/24-hour or first-weekday preference.
    func refreshLocale() {
        let wants24 = Wording.uses24Hour()
        if wants24 != uses24Hour { uses24Hour = wants24 }
        let first = Calendar.autoupdatingCurrent.firstWeekday
        if first != firstWeekday { firstWeekday = first }
    }

    /// The local wall-clock minute right now, for a new event's default time.
    var currentMinuteOfDay: Int { CalendarDay.minuteOfDay(clock(), timeZone: timeZone) }

    // MARK: - Events

    func newEventID() -> String { Self.newID() }

    /// Adds the event, or replaces the one with the same id.
    func saveEvent(_ event: CalendarEvent) {
        if let index = events.firstIndex(where: { $0.id == event.id }) {
            events[index] = event
        } else {
            events.append(event)
        }
        save()
    }

    func deleteEvent(id: String) {
        guard let index = events.firstIndex(where: { $0.id == id }) else { return }
        let removed = events.remove(at: index)
        save()
        offerUndo(.eventDeleted, record: .events([(index, removed)]))
    }

    // MARK: - Tasks

    func addTask(title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let task = TodoTask(id: Self.newID(), title: trimmed, notes: "", assignedAt: currentInstant(), completedAt: nil)
        tasks.append(task)
        lastAddedTaskID = task.id
        refreshClock()
        save()
    }

    /// Replaces the task with the same id. `completedAt` belongs to the check circle, so it isn't touched here.
    func updateTask(id: String, title: String, notes: String, assignedAt: Date) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        tasks[index].notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        tasks[index].assignedAt = assignedAt
        save()
    }

    /// The check circle. On an open task: checks it off, with `completedAt` set at the tap. Within the settle
    /// time: cancels that. On a completed task: reopens it, keeping its original `assignedAt`.
    func toggleDone(id: String) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        if tasks[index].isCompleted {
            tasks[index].completedAt = nil
            cancelSettling(id)
            save()
        } else {
            tasks[index].completedAt = currentInstant()
            checkOffCount += 1
            settling.insert(id)
            save()
            settleTimers[id] = Task { [weak self, settleDelay] in
                try? await Task.sleep(for: settleDelay)
                guard !Task.isCancelled else { return }
                self?.finishSettling(id)
            }
        }
    }

    func deleteTask(id: String) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        let removed = tasks.remove(at: index)
        cancelSettling(id)
        save()
        offerUndo(.taskDeleted, record: .tasks([(index, removed)]))
    }

    /// Removes everything shown under Completed.
    func clearCompleted() {
        let doomed = Set(completedTasks.map(\.id))
        guard !doomed.isEmpty else { return }
        let removed = tasks.enumerated()
            .filter { doomed.contains($0.element.id) }
            .map { (index: $0.offset, task: $0.element) }
        tasks.removeAll { doomed.contains($0.id) }
        save()
        offerUndo(.completedCleared, record: .tasks(removed))
    }

    private func finishSettling(_ id: String) {
        settleTimers[id] = nil
        withMotion { _ = settling.remove(id) }
    }

    private func cancelSettling(_ id: String) {
        settleTimers[id]?.cancel()
        settleTimers[id] = nil
        settling.remove(id)
    }

    // MARK: - Undo

    /// Restores exactly what was removed, with the same ids and dates, back where it was.
    func undoLastDelete() {
        guard let record = undo else { return }
        switch record {
        case .events(let removed):
            for item in removed where !events.contains(where: { $0.id == item.event.id }) {
                events.insert(item.event, at: min(item.index, events.count))
            }
        case .tasks(let removed):
            for item in removed where !tasks.contains(where: { $0.id == item.task.id }) {
                tasks.insert(item.task, at: min(item.index, tasks.count))
            }
        }
        dismissToast()
        save()
    }

    func dismissToast() {
        toastTimer?.cancel()
        toastTimer = nil
        undo = nil
        toast = nil
    }

    /// How long the toast being offered now stays up.
    var currentToastDuration: Duration {
        screenReaderIsRunning() ? max(toastDuration * 3, Self.voiceOverToastMinimum) : toastDuration
    }

    private func offerUndo(_ kind: UndoToast.Kind, record: UndoRecord) {
        toastTimer?.cancel()
        undo = record
        toast = UndoToast(kind: kind)
        toastTimer = Task { [weak self, duration = currentToastDuration] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            withMotion { self?.dismissToast() }
        }
    }

    // MARK: - Backup

    /// The bytes of a backup, in the shared format.
    func exportData() throws -> Data {
        try DaybookFile.encode(DaybookContents(events: events, tasks: tasks), exportedAt: currentInstant())
    }

    /// Replaces all data. Validation has already happened by the time a `DaybookContents` exists.
    func replaceAll(with contents: DaybookContents) {
        settleTimers.values.forEach { $0.cancel() }
        settleTimers = [:]
        settling = []
        dismissToast()
        events = contents.events
        tasks = contents.tasks
        // So the age lines of what just arrived are right from the first look, not from the next tick.
        refreshClock()
        save()
    }

    // MARK: - Disk

    private func load() {
        let manager = FileManager.default
        guard manager.fileExists(atPath: fileURL.path) else { return }
        do {
            let contents = try DaybookFile.decode(Data(contentsOf: fileURL))
            events = contents.events
            tasks = contents.tasks
        } catch {
            notice = preserveDamagedFile() ? .corruptStore : .corruptStoreUntouched
        }
    }

    /// Moves the unreadable file aside untouched. It is never overwritten, and an older copy is never
    /// replaced. Because the original name is now free, the next launch starts clean and says nothing again.
    /// - Returns: false if it couldn't be moved. It then stays where it is, and saving stops, since a save would
    ///   replace it. The next launch tries again.
    private func preserveDamagedFile() -> Bool {
        let manager = FileManager.default
        let folder = fileURL.deletingLastPathComponent()
        var destination = folder.appending(path: "daybook.corrupt.json")
        var attempt = 2
        while manager.fileExists(atPath: destination.path) {
            destination = folder.appending(path: "daybook.corrupt.\(attempt).json")
            attempt += 1
        }
        do {
            try manager.moveItem(at: fileURL, to: destination)
            Self.log.notice("Unreadable store kept as \(destination.lastPathComponent, privacy: .public)")
            return true
        } catch {
            Self.log.error("Unreadable store couldn't be moved aside, so saving is off: \(error.localizedDescription, privacy: .public)")
            savingIsBlocked = true
            return false
        }
    }

    private func save() {
        // Nothing is written over a damaged file that couldn't be moved aside. The notice at launch
        // (`corruptStoreUntouched`) already said changes can’t be saved, so a second alert, which would suggest
        // checking free space, would only mislead.
        guard !savingIsBlocked else { return }
        do {
            let data = try DaybookFile.encode(DaybookContents(events: events, tasks: tasks), exportedAt: currentInstant())
            // The file is only replaced by bytes this app can read back. Otherwise the next launch would find a
            // damaged store, set everything aside and start empty.
            _ = try DaybookFile.decode(data)
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
            lastSaveFailed = false
        } catch {
            Self.log.error("Save failed: \(String(describing: error), privacy: .public)")
            reportSaveFailure()
        }
    }

    /// Tells the user once per run of failures rather than on every change.
    private func reportSaveFailure() {
        if !lastSaveFailed { notice = .saveFailed }
        lastSaveFailed = true
    }

    private static let log = Logger(subsystem: "com.brucegao.daybook", category: "store")

    private static func newID() -> String { UUID().uuidString.lowercased() }
}
