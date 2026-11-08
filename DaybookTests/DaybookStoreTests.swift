import UIKit
import XCTest
@testable import Daybook

/// A clock tests can move by hand.
@MainActor
private final class TestClock {
    var now: Date
    init(_ start: String = "2026-11-01T18:30:00.000Z") { now = Timestamp.parse(start)! }
    func advance(_ seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}

private func day(_ text: String) -> CalendarDay { CalendarDay(string: text)! }

@MainActor
final class DaybookStoreTests: XCTestCase {
    /// A fresh temp folder, removed after the test.
    private func makeFileURL() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "DaybookTests-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        // A nested path, like the real one, so saving has to create its folder.
        return folder.appending(path: "Daybook/daybook.json")
    }

    private func makeStore(url: URL? = nil, clock: TestClock? = nil, timeZone: TimeZone = .gmt,
                           settle: Duration = .seconds(60), toast: Duration = .seconds(60)) throws -> DaybookStore {
        let fileURL = try url ?? makeFileURL()
        let testClock = clock ?? TestClock()
        return DaybookStore(fileURL: fileURL, clock: { testClock.now }, timeZone: timeZone,
                            toastDuration: toast, settleDelay: settle)
    }

    private func event(_ title: String = "Dentist", id: String = "event-1") -> CalendarEvent {
        CalendarEvent(id: id, title: title, notes: "Bring the card", allDay: false, startDay: day("2026-11-05"),
                      startMinutes: 870, endDay: day("2026-11-05"), endMinutes: 930)
    }

    private func fixtureData() throws -> Data {
        try Data(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: "daybook-sample", withExtension: "json")))
    }

    private func writeRaw(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    // MARK: - Persistence

    func testStartsEmptyWithNoFile() throws {
        let store = try makeStore()
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertTrue(store.tasks.isEmpty)
        XCTAssertNil(store.notice)
    }

    func testEveryChangeSavesImmediately() throws {
        let url = try makeFileURL()
        let clock = TestClock()
        let store = try makeStore(url: url, clock: clock)

        store.saveEvent(event())
        XCTAssertEqual(try makeStore(url: url, clock: clock).events, [event()], "Readable right after the change.")

        store.addTask(title: "Essay")
        XCTAssertEqual(try makeStore(url: url, clock: clock).tasks.map(\.title), ["Essay"])

        let id = store.tasks[0].id
        store.toggleDone(id: id)
        XCTAssertNotNil(try makeStore(url: url, clock: clock).tasks[0].completedAt, "Saved at the tap, not after the row settles.")

        store.toggleDone(id: id)
        XCTAssertNil(try makeStore(url: url, clock: clock).tasks[0].completedAt)

        store.updateTask(id: id, title: "New title", notes: "A note", assignedAt: clock.now)
        XCTAssertEqual(try makeStore(url: url, clock: clock).tasks[0].title, "New title")

        store.deleteTask(id: id)
        XCTAssertEqual(try makeStore(url: url, clock: clock).tasks, [])

        store.deleteEvent(id: "event-1")
        XCTAssertEqual(try makeStore(url: url, clock: clock).events, [])
    }

    func testReloadedDataIsExactlyWhatWasSaved() throws {
        let url = try makeFileURL()
        let clock = TestClock("2026-11-01T18:30:00.123Z")
        let first = try makeStore(url: url, clock: clock)
        first.saveEvent(event())
        first.saveEvent(CalendarEvent(id: "TRIP", title: "Trip 写作业", notes: "", allDay: true, startDay: day("2026-11-27"),
                                      startMinutes: nil, endDay: day("2026-12-02"), endMinutes: nil))
        first.addTask(title: "Essay")
        first.toggleDone(id: first.tasks[0].id)
        let second = try makeStore(url: url, clock: clock)
        XCTAssertEqual(second.events, first.events)
        XCTAssertEqual(second.tasks, first.tasks)
    }

    func testSavedFileIsTheSharedFormat() throws {
        let url = try makeFileURL()
        let store = try makeStore(url: url)
        store.addTask(title: "Essay")
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        XCTAssertEqual(root["app"] as? String, "Daybook")
        XCTAssertEqual(root["version"] as? Int, 1)
        XCTAssertNotNil(root["exportedAt"] as? String)
    }

    func testLoadsTheFixtureFromDisk() throws {
        let url = try makeFileURL()
        try writeRaw(fixtureData(), to: url)
        let store = try makeStore(url: url)
        XCTAssertEqual(store.events.count, 5)
        XCTAssertEqual(store.tasks.count, 3)
        XCTAssertNil(store.notice)
    }

    func testDefaultLocationIsApplicationSupport() {
        XCTAssertTrue(DaybookStore.defaultFileURL.path.hasSuffix("Library/Application Support/Daybook/daybook.json"),
                      DaybookStore.defaultFileURL.path)
    }

    // MARK: - A corrupt store

    func testCorruptStoreIsPreservedAndStartsEmptyAndSaysSoOnce() throws {
        let url = try makeFileURL()
        let garbage = Data("{ not really json, but maybe someone's only copy".utf8)
        try writeRaw(garbage, to: url)
        let corruptURL = url.deletingLastPathComponent().appending(path: "daybook.corrupt.json")

        let store = try makeStore(url: url)
        XCTAssertEqual(store.notice, .corruptStore)
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertTrue(store.tasks.isEmpty)
        XCTAssertEqual(try Data(contentsOf: corruptURL), garbage, "The damaged bytes are kept as they were.")

        // Saving afterwards goes to the normal file and leaves the copy alone.
        store.addTask(title: "New life")
        XCTAssertEqual(try Data(contentsOf: corruptURL), garbage, "Not overwritten by later saves.")
        XCTAssertEqual(try DaybookFile.decode(Data(contentsOf: url)).tasks.map(\.title), ["New life"])

        // The next launch reads the new file and has nothing to say.
        let reopened = try makeStore(url: url)
        XCTAssertNil(reopened.notice, "It says so once.")
        XCTAssertEqual(reopened.tasks.map(\.title), ["New life"])
    }

    func testValidJSONThatFailsValidationCountsAsCorrupt() throws {
        let url = try makeFileURL()
        let wrong = Data(#"{"app":"Daybook","version":2,"events":[],"tasks":[]}"#.utf8)
        try writeRaw(wrong, to: url)
        let store = try makeStore(url: url)
        XCTAssertEqual(store.notice, .corruptStore)
        XCTAssertEqual(try Data(contentsOf: url.deletingLastPathComponent().appending(path: "daybook.corrupt.json")), wrong)
    }

    func testSecondCorruptionKeepsTheEarlierCopy() throws {
        let url = try makeFileURL()
        try writeRaw(Data("first".utf8), to: url)
        _ = try makeStore(url: url)
        try writeRaw(Data("second".utf8), to: url)
        _ = try makeStore(url: url)
        let folder = url.deletingLastPathComponent()
        XCTAssertEqual(try Data(contentsOf: folder.appending(path: "daybook.corrupt.json")), Data("first".utf8))
        XCTAssertEqual(try Data(contentsOf: folder.appending(path: "daybook.corrupt.2.json")), Data("second".utf8))
    }

    /// Review L6 and D11. If the damaged file can't be moved aside, the notice says it was left as it was and that
    /// changes can't be saved, rather than that a copy was kept; nothing is ever written over it; and a later change
    /// doesn't raise a second alert about free space. No notice names a file the user can't reach, or the wrong one.
    func testCorruptStoreThatCannotBeMovedAsideIsLeftAloneAndSaysSo() throws {
        let url = try makeFileURL()
        let garbage = Data("{ broken".utf8)
        try writeRaw(garbage, to: url)
        let folder = url.deletingLastPathComponent()
        let manager = FileManager.default
        try manager.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }

        let store = try makeStore(url: url)
        XCTAssertEqual(store.notice, .corruptStoreUntouched)
        XCTAssertFalse(manager.fileExists(atPath: folder.appending(path: "daybook.corrupt.json").path))
        store.notice = nil
        store.addTask(title: "Not kept")
        XCTAssertEqual(try Data(contentsOf: url), garbage, "Never written over.")
        XCTAssertNil(store.notice, "The first notice already said changes can’t be saved.")

        for notice in [StoreNotice.corruptStore, .corruptStoreUntouched, .saveFailed] {
            XCTAssertFalse(notice.message.contains("daybook."), notice.message)
        }
    }

    // MARK: - Undo

    func testUndoRestoresAnEventExactly() throws {
        let store = try makeStore()
        let first = event("First", id: "UPPER-Case-ID")
        let second = event("Second", id: "second")
        store.saveEvent(first)
        store.saveEvent(second)
        let before = store.events

        store.deleteEvent(id: first.id)
        XCTAssertEqual(store.events, [second])
        XCTAssertEqual(store.toast?.kind, .eventDeleted)
        XCTAssertEqual(store.toast?.kind.message, "Event deleted")

        store.undoLastDelete()
        XCTAssertEqual(store.events, before, "Same ids, same dates, same place.")
        XCTAssertNil(store.toast)
    }

    func testUndoRestoresATaskExactly() throws {
        let clock = TestClock("2026-11-01T18:30:00.123Z")
        let store = try makeStore(clock: clock)
        store.addTask(title: "First")
        clock.advance(100)
        store.addTask(title: "Second")
        let id = store.tasks[0].id
        store.updateTask(id: id, title: "First", notes: "Keep this", assignedAt: store.tasks[0].assignedAt)
        let before = store.tasks

        clock.advance(100_000)
        store.deleteTask(id: id)
        XCTAssertEqual(store.tasks.count, 1)
        XCTAssertEqual(store.toast?.kind.message, "Task deleted")

        store.undoLastDelete()
        XCTAssertEqual(store.tasks, before)
    }

    func testUndoRestoresToDisk() throws {
        let url = try makeFileURL()
        let store = try makeStore(url: url)
        store.saveEvent(event())
        store.deleteEvent(id: "event-1")
        XCTAssertEqual(try makeStore(url: url).events, [])
        store.undoLastDelete()
        XCTAssertEqual(try makeStore(url: url).events, [event()])
    }

    func testClearCompletedAndUndo() throws {
        let clock = TestClock()
        let store = try makeStore(clock: clock, settle: .milliseconds(1))
        for title in ["One", "Two", "Three", "Four"] {
            store.addTask(title: title)
            clock.advance(60)
        }
        store.toggleDone(id: store.tasks[0].id)
        store.toggleDone(id: store.tasks[2].id)
        let before = store.tasks
        try settle(store)

        store.clearCompleted()
        XCTAssertEqual(store.tasks.map(\.title), ["Two", "Four"])
        XCTAssertEqual(store.toast?.kind.message, "Completed tasks cleared")

        store.undoLastDelete()
        XCTAssertEqual(store.tasks, before, "Each back in its place, with completedAt intact.")
    }

    func testClearLeavesATaskStillSettling() throws {
        let store = try makeStore()
        store.addTask(title: "Just checked")
        store.toggleDone(id: store.tasks[0].id)
        store.clearCompleted()
        XCTAssertEqual(store.tasks.count, 1, "It isn't under Completed yet.")
    }

    func testANewToastReplacesTheOld() throws {
        let store = try makeStore()
        store.saveEvent(event())
        store.addTask(title: "Essay")
        store.deleteEvent(id: "event-1")
        let firstToast = store.toast
        store.deleteTask(id: store.tasks[0].id)
        XCTAssertNotEqual(store.toast?.id, firstToast?.id)
        XCTAssertEqual(store.toast?.kind, .taskDeleted)

        store.undoLastDelete()
        XCTAssertEqual(store.tasks.count, 1, "Undo acts on the newest toast.")
        XCTAssertEqual(store.events.count, 0, "The older offer is gone.")
    }

    func testToastGoesAwayByItself() throws {
        let store = try makeStore(toast: .milliseconds(30))
        store.saveEvent(event())
        store.deleteEvent(id: "event-1")
        XCTAssertNotNil(store.toast)
        let gone = expectation(for: NSPredicate { _, _ in MainActor.assumeIsolated { store.toast == nil } },
                               evaluatedWith: nil)
        wait(for: [gone], timeout: 5)
        store.undoLastDelete()
        XCTAssertTrue(store.events.isEmpty, "Too late to undo.")
    }

    func testRestoringAroundNewlyAddedItemsLosesNothing() throws {
        let store = try makeStore()
        store.addTask(title: "One")
        store.addTask(title: "Two")
        store.deleteTask(id: store.tasks[0].id)
        store.addTask(title: "Three")
        store.undoLastDelete()
        XCTAssertEqual(store.tasks.map(\.title), ["One", "Two", "Three"])
    }

    // MARK: - Tasks

    func testNewTaskIsAssignedNowAndGoesLast() throws {
        let clock = TestClock()
        let store = try makeStore(clock: clock)
        store.addTask(title: "First")
        clock.advance(10)
        store.addTask(title: "  Second  ")
        XCTAssertEqual(store.openTasks.map(\.title), ["First", "Second"], "Trimmed, and at the bottom.")
        XCTAssertEqual(store.openTasks[1].assignedAt, clock.now)
        XCTAssertNil(store.openTasks[1].completedAt)
    }

    func testBlankTaskIsIgnored() throws {
        let store = try makeStore()
        store.addTask(title: "")
        store.addTask(title: "   \n  ")
        XCTAssertTrue(store.tasks.isEmpty)
    }

    func testOpenTasksSortOldestFirst() throws {
        let url = try makeFileURL()
        try writeRaw(Data("""
        {"app":"Daybook","version":1,"events":[],"tasks":[
          {"id":"c","title":"Newest","assignedAt":"2026-10-30T00:00:00Z"},
          {"id":"a","title":"Oldest","assignedAt":"2026-01-01T00:00:00Z"},
          {"id":"d","title":"Done","assignedAt":"2025-01-01T00:00:00Z","completedAt":"2026-01-01T00:00:00Z"},
          {"id":"b","title":"Middle","assignedAt":"2026-06-01T00:00:00Z"}
        ]}
        """.utf8), to: url)
        let store = try makeStore(url: url)
        XCTAssertEqual(store.openTasks.map(\.title), ["Oldest", "Middle", "Newest"])
        XCTAssertEqual(store.openCount, 3)
    }

    func testCompletedTasksSortNewestDoneFirst() throws {
        let url = try makeFileURL()
        try writeRaw(Data("""
        {"app":"Daybook","version":1,"events":[],"tasks":[
          {"id":"a","title":"Done long ago","assignedAt":"2020-01-01T00:00:00Z","completedAt":"2021-01-01T00:00:00Z"},
          {"id":"b","title":"Done recently","assignedAt":"2020-01-01T00:00:00Z","completedAt":"2026-10-01T00:00:00Z"},
          {"id":"c","title":"Done between","assignedAt":"2020-01-01T00:00:00Z","completedAt":"2024-01-01T00:00:00Z"}
        ]}
        """.utf8), to: url)
        let store = try makeStore(url: url)
        XCTAssertEqual(store.completedTasks.map(\.title), ["Done recently", "Done between", "Done long ago"])
    }

    func testCheckingOffSetsCompletedAtAtTheTapAndStaysInPlaceWhileSettling() throws {
        let clock = TestClock()
        let store = try makeStore(clock: clock)
        store.addTask(title: "Essay")
        let id = store.tasks[0].id

        clock.advance(120)
        let tapTime = clock.now
        store.toggleDone(id: id)
        XCTAssertEqual(store.tasks[0].completedAt, tapTime)
        XCTAssertEqual(store.openTasks.map(\.id), [id], "Still in the open list for the moment.")
        XCTAssertTrue(store.completedTasks.isEmpty)
        XCTAssertEqual(store.openCount, 0, "But it already doesn't count as open.")
        XCTAssertEqual(store.checkOffCount, 1)

        clock.advance(5)
        XCTAssertEqual(store.tasks[0].completedAt, tapTime, "Not moved by the wait.")
    }

    func testTheRowMovesToCompletedAfterTheSettleDelay() throws {
        let store = try makeStore(settle: .milliseconds(20))
        store.addTask(title: "Essay")
        store.toggleDone(id: store.tasks[0].id)
        try settle(store)
        XCTAssertTrue(store.openTasks.isEmpty)
        XCTAssertEqual(store.completedTasks.map(\.title), ["Essay"])
    }

    func testTappingAgainWhileSettlingCancels() throws {
        let store = try makeStore(settle: .milliseconds(50))
        store.addTask(title: "Essay")
        let id = store.tasks[0].id
        store.toggleDone(id: id)
        store.toggleDone(id: id)
        XCTAssertNil(store.tasks[0].completedAt)
        XCTAssertEqual(store.openTasks.map(\.id), [id])
        XCTAssertEqual(store.openCount, 1)
        XCTAssertTrue(store.settling.isEmpty)

        // Even once the original delay has passed.
        let waited = expectation(description: "the delay passed")
        Task { @MainActor in
            try await Task.sleep(for: .milliseconds(120))
            waited.fulfill()
        }
        wait(for: [waited], timeout: 5)
        XCTAssertEqual(store.openTasks.map(\.id), [id])
        XCTAssertTrue(store.completedTasks.isEmpty)
    }

    func testReopeningKeepsTheOriginalAssignedAt() throws {
        let clock = TestClock()
        let store = try makeStore(clock: clock, settle: .milliseconds(1))
        store.addTask(title: "Essay")
        let id = store.tasks[0].id
        let assignedAt = store.tasks[0].assignedAt
        clock.advance(10_000)
        store.toggleDone(id: id)
        try settle(store)
        XCTAssertEqual(store.completedTasks.count, 1)

        clock.advance(10_000)
        store.toggleDone(id: id)
        XCTAssertEqual(store.tasks[0].assignedAt, assignedAt)
        XCTAssertNil(store.tasks[0].completedAt)
        XCTAssertEqual(store.openTasks.map(\.id), [id])
        XCTAssertEqual(store.checkOffCount, 1, "Reopening isn't a check-off, so no success haptic.")
    }

    func testEditingATaskLeavesCompletedAtAlone() throws {
        let store = try makeStore()
        store.addTask(title: "Essay")
        let id = store.tasks[0].id
        store.toggleDone(id: id)
        let completedAt = store.tasks[0].completedAt
        store.updateTask(id: id, title: "  Better title ", notes: " Note ", assignedAt: store.tasks[0].assignedAt)
        XCTAssertEqual(store.tasks[0].title, "Better title")
        XCTAssertEqual(store.tasks[0].notes, "Note")
        XCTAssertEqual(store.tasks[0].completedAt, completedAt)
    }

    func testDeletingWhileSettlingLeavesNothingBehind() throws {
        let store = try makeStore(settle: .milliseconds(20))
        store.addTask(title: "Essay")
        let id = store.tasks[0].id
        store.toggleDone(id: id)
        store.deleteTask(id: id)
        XCTAssertTrue(store.settling.isEmpty)
        store.undoLastDelete()
        XCTAssertEqual(store.completedTasks.map(\.id), [id], "Restored as it was: completed.")
    }

    // MARK: - Events

    func testSavingAnExistingEventReplacesIt() throws {
        let store = try makeStore()
        store.saveEvent(event("Before"))
        store.saveEvent(event("After"))
        XCTAssertEqual(store.events.map(\.title), ["After"])
    }

    func testEventsOnADayIsTheAgenda() throws {
        let store = try makeStore()
        store.saveEvent(event())
        XCTAssertEqual(store.events(on: day("2026-11-05")).map(\.title), ["Dentist"])
        XCTAssertEqual(store.events(on: day("2026-11-06")), [])
    }

    // MARK: - Backup

    func testExportThenReplaceAllRoundTrips() throws {
        let clock = TestClock()
        let store = try makeStore(clock: clock)
        store.saveEvent(event())
        store.addTask(title: "Essay")
        let bytes = try store.exportData()

        let other = try makeStore(clock: clock)
        other.replaceAll(with: try DaybookFile.decode(bytes))
        XCTAssertEqual(other.events, store.events)
        XCTAssertEqual(other.tasks, store.tasks)
    }

    func testReplaceAllSavesAndForgetsTheToast() throws {
        let url = try makeFileURL()
        let store = try makeStore(url: url)
        store.saveEvent(event())
        store.deleteEvent(id: "event-1")
        store.replaceAll(with: try DaybookFile.decode(fixtureData()))
        XCTAssertNil(store.toast)
        store.undoLastDelete()
        XCTAssertEqual(store.events.count, 5, "An old undo can't touch imported data.")
        XCTAssertEqual(try makeStore(url: url).events.count, 5)
    }

    func testReplaceAllBringsTheClockUpToDate() throws {
        let clock = TestClock()
        let store = try makeStore(clock: clock)
        clock.advance(30)
        store.replaceAll(with: DaybookContents())
        XCTAssertEqual(store.now, clock.now, "An imported task's age is right from the first look.")
    }

    /// The import path: validation happens first, so a bad file never reaches the store.
    func testInvalidBackupChangesNothing() throws {
        let url = try makeFileURL()
        let store = try makeStore(url: url)
        store.saveEvent(event())
        store.addTask(title: "Essay")
        let eventsBefore = store.events
        let tasksBefore = store.tasks
        let bytesBefore = try Data(contentsOf: url)

        let flow = BackupFlow()
        let badFile = url.deletingLastPathComponent().appending(path: "bad.json")
        try Data(#"{"app":"Daybook","version":99,"events":[],"tasks":[]}"#.utf8).write(to: badFile)
        flow.receive(result: .success(badFile))

        XCTAssertTrue(flow.showsRejection)
        XCTAssertNil(flow.pendingImport)
        XCTAssertEqual(store.events, eventsBefore)
        XCTAssertEqual(store.tasks, tasksBefore)
        XCTAssertEqual(try Data(contentsOf: url), bytesBefore, "Nothing even rewrote the file.")
    }

    func testValidBackupWaitsForConfirmation() throws {
        let url = try makeFileURL()
        let store = try makeStore(url: url)
        store.addTask(title: "Mine")

        let flow = BackupFlow()
        let goodFile = url.deletingLastPathComponent().appending(path: "good.json")
        try fixtureData().write(to: goodFile)
        flow.receive(result: .success(goodFile))

        XCTAssertFalse(flow.showsRejection)
        XCTAssertEqual(flow.pendingImport?.events.count, 5)
        XCTAssertEqual(flow.pendingImport?.tasks.count, 3)
        XCTAssertEqual(store.tasks.map(\.title), ["Mine"], "Nothing changes until the user says so.")
    }

    func testCancelledPickerDoesNothing() throws {
        let flow = BackupFlow()
        flow.receive(result: .failure(CocoaError(.userCancelled)))
        XCTAssertFalse(flow.showsRejection)
        XCTAssertNil(flow.pendingImport)
    }

    // MARK: - The clock

    func testRefreshClockMovesNowAndRollsTheDay() throws {
        let clock = TestClock("2026-11-01T23:59:30.000Z")
        let store = try makeStore(clock: clock)
        XCTAssertEqual(store.today, day("2026-11-01"))
        clock.advance(10)
        store.refreshClock()
        XCTAssertEqual(store.now, clock.now)
        XCTAssertEqual(store.today, day("2026-11-01"))
        clock.advance(30)
        store.refreshClock()
        XCTAssertEqual(store.today, day("2026-11-02"))
    }

    func testTodayOnThe25HourDay() throws {
        // Chicago: 2026-11-01 runs from 05:00 UTC to 06:00 UTC the next day, 25 hours later.
        let chicago = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let clock = TestClock("2026-11-01T05:00:00.000Z")
        let store = try makeStore(clock: clock, timeZone: chicago)
        XCTAssertEqual(store.today, day("2026-11-01"))
        clock.advance(24 * 3_600)
        store.refreshClock()
        XCTAssertEqual(store.today, day("2026-11-01"), "24 hours later, still the same long day.")
        clock.advance(3_599)
        store.refreshClock()
        XCTAssertEqual(store.today, day("2026-11-01"))
        clock.advance(1)
        store.refreshClock()
        XCTAssertEqual(store.today, day("2026-11-02"))
    }

    func testCurrentMinuteOfDayIsLocal() throws {
        let chicago = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let store = try makeStore(clock: TestClock("2026-11-01T20:30:00.000Z"), timeZone: chicago)
        XCTAssertEqual(store.currentMinuteOfDay, 14 * 60 + 30, "CST on this afternoon.")
    }

    // MARK: - Review fixes

    /// Review L1. The file is only replaced by bytes the app can read back. Before, an instant before year 1 was
    /// written as `00-1-12-31…`, and the next launch set everything aside and started empty.
    func testSaveNeverReplacesTheFileWithBytesItCannotReadBack() throws {
        let url = try makeFileURL()
        let store = try makeStore(url: url)
        store.addTask(title: "Essay")
        let good = try Data(contentsOf: url)
        let id = try XCTUnwrap(store.tasks.first?.id)

        store.updateTask(id: id, title: "Essay", notes: "", assignedAt: Timestamp.earliest.addingTimeInterval(-3_600))
        XCTAssertEqual(try Data(contentsOf: url), good, "The last good file stays.")
        XCTAssertEqual(store.notice, .saveFailed, "And the user hears that the change wasn't saved.")

        let reopened = try makeStore(url: url)
        XCTAssertNil(reopened.notice)
        XCTAssertEqual(reopened.tasks.map(\.title), ["Essay"])
    }

    /// Review L1. Data at the very edges of the format survives Replace and the next launch.
    func testDataAtTheFormatsEdgesSurvivesReplaceAndRelaunch() throws {
        let url = try makeFileURL()
        let store = try makeStore(url: url)
        let edge = CalendarEvent(id: "edge", title: "Far away", notes: "", allDay: false, startDay: day("9999-12-31"),
                                 startMinutes: 1_380, endDay: day("9999-12-31"), endMinutes: 1_439)
        let old = TodoTask(id: "old", title: "Old", notes: "", assignedAt: Timestamp.earliest, completedAt: Timestamp.latest)
        store.replaceAll(with: DaybookContents(events: [edge], tasks: [old]))

        let reopened = try makeStore(url: url)
        XCTAssertNil(reopened.notice)
        XCTAssertEqual(reopened.events, [edge])
        XCTAssertEqual(reopened.tasks, [old])
    }

    /// Review D7. With VoiceOver running the undo toast stays three times as long, and at least 15 seconds: hearing
    /// "Task deleted" and then finding Undo takes longer than seeing it.
    func testTheToastWaitsLongerForVoiceOver() throws {
        let sighted = DaybookStore(fileURL: try makeFileURL(), toastDuration: .seconds(5), screenReaderIsRunning: { false })
        XCTAssertEqual(sighted.currentToastDuration, .seconds(5))
        let listening = DaybookStore(fileURL: try makeFileURL(), toastDuration: .seconds(5), screenReaderIsRunning: { true })
        XCTAssertEqual(listening.currentToastDuration, .seconds(15))
        let slower = DaybookStore(fileURL: try makeFileURL(), toastDuration: .seconds(8), screenReaderIsRunning: { true })
        XCTAssertEqual(slower.currentToastDuration, .seconds(24))

        let quick = DaybookStore(fileURL: try makeFileURL(), toastDuration: .milliseconds(30), screenReaderIsRunning: { true })
        quick.addTask(title: "Essay")
        quick.deleteTask(id: try XCTUnwrap(quick.tasks.first?.id))
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "a moment")], timeout: 0.5)
        XCTAssertNotNil(quick.toast, "Still up long after the sighted 30 ms.")
    }

    /// Review L5. One window: two windows shared one store and one navigator, so saving an editor in one brought back
    /// an event deleted in the other.
    func testTheAppHasOneWindow() throws {
        let manifest = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "UIApplicationSceneManifest") as? [String: Any])
        XCTAssertEqual(manifest["UIApplicationSupportsMultipleScenes"] as? Bool, false)
        XCTAssertFalse(UIApplication.shared.supportsMultipleScenes)
    }

    /// Waits for every settling row to move into Completed.
    private func settle(_ store: DaybookStore) throws {
        let settled = expectation(for: NSPredicate { _, _ in MainActor.assumeIsolated { store.settling.isEmpty } },
                                  evaluatedWith: nil)
        wait(for: [settled], timeout: 5)
    }
}
