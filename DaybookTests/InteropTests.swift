import XCTest
@testable import Daybook

private func day(_ text: String) -> CalendarDay { CalendarDay(string: text)! }

/// Backups that really crossed between the two products, so the app and the website stay able to swap data.
///
/// `Fixtures/web-export.json` was exported by the website through its own interface in Chrome
/// (`node test/make-web-export.mjs` in ~/daybook-web). `Fixtures/ios-export.json` is what this app's export writes
/// (`testThisAppsExportIsStillTheSampleTheWebsiteReads`). The website's tests load identical copies of both files.
@MainActor
final class InteropTests: XCTestCase {
    private let chicago = TimeZone(identifier: "America/Chicago")!

    private func fixture(_ name: String) throws -> URL {
        try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json"),
                      "Fixtures/\(name).json should be in the test bundle.")
    }

    /// A fresh store file in a temp folder, removed after the test.
    private func makeFileURL() -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "InteropTests-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder.appending(path: "Daybook/daybook.json")
    }

    private func makeStore(now: String, fileURL: URL) throws -> DaybookStore {
        let instant = try XCTUnwrap(Timestamp.parse(now))
        return DaybookStore(fileURL: fileURL, clock: { instant }, timeZone: chicago,
                            toastDuration: .seconds(60), settleDelay: .milliseconds(1))
    }

    /// The path a file picked in the Files sheet takes, then Replace on the question.
    private func importThroughTheMenu(_ url: URL, into store: DaybookStore) throws {
        let flow = BackupFlow()
        flow.receive(result: .success(url))
        XCTAssertFalse(flow.showsRejection, "\(url.lastPathComponent) was refused.")
        store.replaceAll(with: try XCTUnwrap(flow.pendingImport))
    }

    /// The file's items as plain JSON values, read without any Daybook code.
    private func rawItems(_ data: Data) throws -> (events: [[String: Any]], tasks: [[String: Any]]) {
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        return (try XCTUnwrap(object["events"] as? [[String: Any]]), try XCTUnwrap(object["tasks"] as? [[String: Any]]))
    }

    /// Byte for byte, so a change in Unicode normalisation would show. Swift's `==` treats é and e + ́ as equal.
    private func assertSameText(_ value: String, _ raw: Any?, _ what: String, line: UInt = #line) {
        XCTAssertEqual(Array(value.utf8), Array(((raw as? String) ?? "").utf8), what, line: line)
    }

    private func assertSameItems(_ contents: DaybookContents, as data: Data, line: UInt = #line) throws {
        let raw = try rawItems(data)
        XCTAssertEqual(contents.events.count, raw.events.count, line: line)
        XCTAssertEqual(contents.tasks.count, raw.tasks.count, line: line)
        for (event, json) in zip(contents.events, raw.events) {
            let name = "event \(event.id)"
            assertSameText(event.id, json["id"], name, line: line)
            assertSameText(event.title, json["title"], "\(name) title", line: line)
            assertSameText(event.notes, json["notes"], "\(name) notes", line: line)
            XCTAssertEqual(event.allDay, json["allDay"] as? Bool, "\(name) allDay", line: line)
            XCTAssertEqual(event.startDay.string, json["startDay"] as? String, "\(name) startDay", line: line)
            XCTAssertEqual(event.startMinutes, json["startMinutes"] as? Int, "\(name) startMinutes", line: line)
            XCTAssertEqual(event.endDay.string, json["endDay"] as? String, "\(name) endDay", line: line)
            XCTAssertEqual(event.endMinutes, json["endMinutes"] as? Int, "\(name) endMinutes", line: line)
        }
        for (task, json) in zip(contents.tasks, raw.tasks) {
            let name = "task \(task.id)"
            assertSameText(task.id, json["id"], name, line: line)
            assertSameText(task.title, json["title"], "\(name) title", line: line)
            assertSameText(task.notes, json["notes"], "\(name) notes", line: line)
            XCTAssertEqual(Timestamp.format(task.assignedAt), json["assignedAt"] as? String, "\(name) assignedAt", line: line)
            XCTAssertEqual(task.completedAt.map(Timestamp.format), json["completedAt"] as? String, "\(name) completedAt", line: line)
        }
    }

    private func agenda(_ store: DaybookStore, _ text: String) -> [String] {
        let date = day(text)
        return store.events(on: date).map { "\($0.title) | \($0.timeLine(on: date, uses24Hour: false))" }
    }

    // MARK: - From the website

    func testTheWebsitesExportImportsFieldForField() throws {
        let url = try fixture("web-export")
        let file = makeFileURL()
        let store = try makeStore(now: "2026-11-02T18:00:00.000Z", fileURL: file)
        try importThroughTheMenu(url, into: store)
        try assertSameItems(DaybookContents(events: store.events, tasks: store.tasks), as: Data(contentsOf: url))
        XCTAssertNil(store.notice)

        // Saved on import, and the next launch reads the same.
        let reopened = try makeStore(now: "2026-11-02T18:00:00.000Z", fileURL: file)
        XCTAssertEqual(reopened.events, store.events)
        XCTAssertEqual(reopened.tasks, store.tasks)

        // Exporting it again gives the website back exactly what it wrote, as JSON values.
        let original = try rawItems(Data(contentsOf: url)), again = try rawItems(store.exportData())
        XCTAssertEqual(again.events as NSArray, original.events as NSArray)
        XCTAssertEqual(again.tasks as NSArray, original.tasks as NSArray)
    }

    /// What the website's own screens showed for this data, read here on the app's side.
    func testTheWebsitesExportReadsTheSameHere() throws {
        let store = try makeStore(now: "2026-11-02T18:00:00.000Z", fileURL: makeFileURL())
        try importThroughTheMenu(fixture("web-export"), into: store)

        XCTAssertEqual(agenda(store, "2026-11-01"), ["Conférence ✈️ 東京 | Starts 10:30 PM"])
        XCTAssertEqual(agenda(store, "2026-11-02"), ["Conférence ✈️ 東京 | All day", "🎂 生日派对 Party | 7:00 PM – 12:00 AM",
                                                     "Night shift 🌙 | Starts 10:00 PM", "Last minute | 11:00 PM – 11:59 PM"])
        // The party ends exactly at midnight, so it isn't on the 3rd.
        XCTAssertEqual(agenda(store, "2026-11-03"), ["Conférence ✈️ 東京 | All day", "Night shift 🌙 | Ends 6:00 AM"])
        XCTAssertEqual(agenda(store, "2026-11-04"), ["Conférence ✈️ 東京 | Ends 8:15 AM"])
        XCTAssertEqual(agenda(store, "2026-11-23"), ["家庭旅行 Family trip | All day"])
        XCTAssertEqual(agenda(store, "2026-11-24"), [])
        XCTAssertEqual(agenda(store, "2026-12-31"), ["Party | 8:00 PM – 12:00 AM"])
        XCTAssertEqual(agenda(store, "2027-01-01"), [])
        XCTAssertEqual(agenda(store, "2027-03-14"), ["Spring forward 🌸 | 1:30 AM – 3:30 AM"])
        let party = try XCTUnwrap(store.events.first { $0.title == "🎂 生日派对 Party" })
        XCTAssertEqual(party.notes, "第一行\nSecond line 🎈")
        XCTAssertEqual(store.events.first { $0.title == "家庭旅行 Family trip" }?.notes, "“Quotes” & <tags>")

        XCTAssertEqual(store.openTasks.map { "\($0.title) | \(Wording.age(elapsed: store.now.timeIntervalSince($0.assignedAt)))" }, [
            "Reply to Coach | Assigned 2 months ago",
            "Finish the essay | Assigned 4 days ago",
            "写作文 ✍️ 800字 | Assigned 1 day ago",
            "Résumé: “quotes” & <angle> brackets | Assigned 1 hour ago",
        ])
        XCTAssertEqual(store.openTasks.map(\.notes)[2], "题目：我的家乡\n至少 800 字 📝")
        XCTAssertEqual(store.completedTasks.map {
            "\($0.title) | \(Wording.doneLine(completedAt: $0.completedAt!, assignedAt: $0.assignedAt, currentYear: 2026, timeZone: chicago))"
        }, [
            "Call 👵🏻 about the 🎄 plans | Done Nov 2 · took under a minute",
            "Return library books | Done Oct 23 · took 3 days",
        ])
        XCTAssertEqual(Wording.importQuestion(events: store.events.count, tasks: store.tasks.count),
                       "Replace everything here with 11 events and 6 tasks from this backup?")
    }

    /// Same-time events tie on the title, which both products compare the same way. The website's
    /// test/unit/interop.test.mjs holds this exact list and order.
    func testSameTimeEventsSortByTitleTheWayTheWebsiteDoes() {
        let titles = ["apple", "Apple", "Éclair", "eclair", "Item 10", "Item 9", "Zed", "zebra", "Ab", "a b", "Äpfel",
                      "写作业", "🎂 Party", "123", "ápple"]
        let events = titles.enumerated().map { index, title in
            CalendarEvent(id: "tie-\(index < 10 ? "0" : "")\(index)", title: title, notes: "", allDay: false,
                          startDay: day("2026-11-20"), startMinutes: 600, endDay: day("2026-11-20"), endMinutes: 660)
        }
        XCTAssertEqual(Agenda.events(on: day("2026-11-20"), from: events).map(\.title), [
            "🎂 Party", "123", "a b", "Ab", "Äpfel", "apple", "Apple", "ápple", "Éclair", "eclair", "Item 9", "Item 10",
            "zebra", "Zed", "写作业",
        ])
    }

    /// A file one product takes, the other takes too: UTF-8 only, and only strings that are real Unicode. The website's
    /// tests check the same files (test/unit/interop.test.mjs, test/e2e/interop.test.mjs).
    func testOnlyFilesTheWebsiteAlsoReadsAreAccepted() throws {
        let json = #"{"app":"Daybook","version":1,"events":[],"tasks":[{"id":"t","title":"TITLE","assignedAt":"2026-10-29T13:00:00Z"}]}"#
        func file(title: [UInt8]) -> Data {
            let parts = json.components(separatedBy: "TITLE")
            return Data(parts[0].utf8) + Data(title) + Data(parts[1].utf8)
        }
        func utf16LE(_ text: String) -> Data { text.data(using: .utf16LittleEndian)! }

        XCTAssertNoThrow(try DaybookFile.decode(Data([0xEF, 0xBB, 0xBF]) + Data(json.utf8)), "UTF-8 with a byte order mark")
        XCTAssertNoThrow(try DaybookFile.decode(file(title: Array("😀 写".utf8))))
        XCTAssertNoThrow(try DaybookFile.decode(file(title: Array(#"😀"#.utf8))), "an escaped surrogate pair is 😀")
        let refused: [(String, Data)] = [
            ("UTF-16 with a byte order mark", Data([0xFF, 0xFE]) + utf16LE(json)),
            ("UTF-16 without one", utf16LE(json)),
            ("a byte that isn't UTF-8", file(title: [0x41, 0xFF, 0x42])),
            ("an overlong encoding", file(title: [0xC0, 0xAF])),
            ("a surrogate written as UTF-8", file(title: [0xED, 0xA0, 0xBD])),
            ("half an emoji", file(title: Array(#"\ud83d"#.utf8))),
        ]
        for (what, data) in refused {
            XCTAssertThrowsError(try DaybookFile.decode(data), what)
        }

        // A control character in a title is escaped on the way out, so the file stays readable.
        let task = TodoTask(id: "t", title: "a\u{0}b\u{1F}c", notes: "", assignedAt: Date(timeIntervalSince1970: 0))
        let written = try DaybookFile.encode(DaybookContents(tasks: [task]), exportedAt: Date(timeIntervalSince1970: 0))
        XCTAssertFalse(written.contains(0))
        XCTAssertEqual(try DaybookFile.decode(written).tasks, [task])
    }

    // MARK: - To the website

    /// Builds a backup the way a person would in the app: import the shared fixture, then the editors' own paths.
    /// Every task is checked off between 08:00 and 15:00 UTC, so its `Done` day is the same in Los Angeles, Chicago
    /// and Tokyo, the zones the website's tests run in.
    private func makeIOSExport() throws -> Data {
        let clock = Clock("2025-12-30T12:00:00.000Z")
        let store = DaybookStore(fileURL: makeFileURL(), clock: { clock.now }, timeZone: chicago,
                                 toastDuration: .seconds(60), settleDelay: .seconds(60))
        try importThroughTheMenu(fixture("daybook-sample"), into: store)

        func addEvent(_ edit: (inout EventDraft) -> Void) {
            var draft = EventDraft(newOn: store.today, today: store.today, minuteOfDay: store.currentMinuteOfDay)
            edit(&draft)
            store.saveEvent(draft.makeEvent(id: store.newEventID()))
        }
        func task(_ title: String) -> String { store.tasks.first { $0.title == title }!.id }

        // Last year, so its Done line carries the year.
        store.addTask(title: "Old year ✓ 旧年")
        clock.set("2025-12-31T12:00:00.000Z")
        store.toggleDone(id: task("Old year ✓ 旧年"))

        clock.set("2026-11-02T12:41:07.123Z")
        store.refreshClock()
        addEvent {
            $0.title = " 🌃 夜市 Night market "
            $0.notes = "多行\nnotes ✨\n"
            $0.setStart(day: day("2026-11-02"), minutes: 20 * 60)
            $0.setEnd(day: day("2026-11-03"), minutes: 0)
        }
        addEvent {
            $0.title = "Ski week ⛷️ スキー"
            $0.setAllDay(true)
            $0.setStart(day: day("2026-12-26"), minutes: 0)
            $0.setEnd(day: day("2027-01-02"), minutes: 0)
        }
        addEvent {
            $0.title = "Red-eye ✈️"
            $0.setStart(day: day("2026-11-01"), minutes: 23 * 60 + 30)
            $0.setEnd(day: day("2026-11-02"), minutes: 6 * 60 + 45)
        }
        addEvent {
            $0.title = "DST check 🕑"
            $0.setStart(day: day("2027-03-14"), minutes: 2 * 60 + 30)
            $0.setEnd(day: day("2027-03-14"), minutes: 3 * 60 + 15)
        }
        addEvent {
            $0.title = "Workshop 🧪 实验"
            $0.notes = "Room 4B — bring “goggles”"
            $0.setStart(day: day("2026-11-09"), minutes: 9 * 60)
            $0.setEnd(day: day("2026-11-11"), minutes: 17 * 60 + 30)
        }
        addEvent {
            $0.title = "Sunrise yoga"
            $0.setStart(day: day("2026-11-04"), minutes: 6 * 60)
            $0.setEnd(day: day("2026-11-04"), minutes: 7 * 60)
        }

        store.addTask(title: "📔 写日记")
        clock.advance(1)
        store.addTask(title: "Pack for 🇯🇵 trip — 東京")
        clock.advance(1)
        store.addTask(title: "  Buy “good” <paper> & pens  ")
        // The second 1:30 AM of the night the clocks went back (CST, not CDT).
        store.updateTask(id: task("📔 写日记"), title: "📔 写日记", notes: "每天 15 分钟\nTry 🙂",
                         assignedAt: try XCTUnwrap(Timestamp.parse("2026-11-01T07:30:00.000Z")))
        // Reopened: keeps its assignedAt, loses completedAt.
        store.toggleDone(id: "task-done")

        clock.set("2026-11-04T13:10:00.000Z")
        store.toggleDone(id: task("Pack for 🇯🇵 trip — 東京"))
        return try store.exportData()
    }

    /// The file with the ids the app made up blanked out, since those are new on every run.
    private func withoutMadeUpIDs(_ data: Data) throws -> NSDictionary {
        let fixtureIDs = try rawItems(Data(contentsOf: fixture("daybook-sample")))
        let kept = Set((fixtureIDs.events + fixtureIDs.tasks).compactMap { $0["id"] as? String })
        let uuid = try Regex("^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["events", "tasks"] {
            object[key] = try XCTUnwrap(object[key] as? [[String: Any]]).map { item in
                var item = item
                let id = item["id"] as? String ?? ""
                if !kept.contains(id) {
                    XCTAssertNotNil(id.wholeMatch(of: uuid), "A made-up id is a lowercase UUID: \(id)")
                    item["id"] = "made-up"
                }
                return item
            }
        }
        return object as NSDictionary
    }

    /// Set `TEST_RUNNER_DAYBOOK_WRITE_IOS_EXPORT=/path/ios-export.json` on `xcodebuild test` to write a new sample.
    /// Copy it to Fixtures/ and to ~/daybook-web/test/fixtures/ (the two copies stay identical).
    func testThisAppsExportIsStillTheSampleTheWebsiteReads() throws {
        let data = try makeIOSExport()
        if let path = ProcessInfo.processInfo.environment["DAYBOOK_WRITE_IOS_EXPORT"] {
            try data.write(to: URL(fileURLWithPath: path))
        }
        let sample = try Data(contentsOf: fixture("ios-export"))
        XCTAssertEqual(try withoutMadeUpIDs(data), try withoutMadeUpIDs(sample))
        // Byte for byte what the writer makes of it: key order, nulls, three fractional digits.
        let exportedAt = try XCTUnwrap(Timestamp.parse("2026-11-04T13:10:00.000Z"))
        XCTAssertEqual(String(decoding: try DaybookFile.encode(DaybookFile.decode(sample), exportedAt: exportedAt), as: UTF8.self),
                       String(decoding: sample, as: UTF8.self))
        try assertSameItems(DaybookFile.decode(sample), as: sample)
    }
}

/// A clock the test moves by hand.
@MainActor
private final class Clock {
    var now: Date
    init(_ text: String) { now = Timestamp.parse(text)! }
    func set(_ text: String) { now = Timestamp.parse(text)! }
    func advance(_ seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}
