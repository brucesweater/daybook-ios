import XCTest
@testable import Daybook

/// The shared format, against the fixture both products must load.
final class DaybookFileTests: XCTestCase {
    private func fixtureData() throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "daybook-sample", withExtension: "json"),
                                "Fixtures/daybook-sample.json should be in the test bundle.")
        return try Data(contentsOf: url)
    }

    private func decode(_ json: String) throws -> DaybookContents {
        try DaybookFile.decode(Data(json.utf8))
    }

    /// A valid file with one event or task body swapped in.
    private func file(events: String = "[]", tasks: String = "[]") -> String {
        """
        {"app":"Daybook","version":1,"exportedAt":"2026-11-01T18:30:00.000Z","events":\(events),"tasks":\(tasks)}
        """
    }

    // MARK: - The fixture

    func testFixtureLoadsAllItsEventsAndTasks() throws {
        let contents = try DaybookFile.decode(fixtureData())
        XCTAssertEqual(contents.events.count, 5)
        XCTAssertEqual(contents.tasks.count, 3)
    }

    func testFixtureKeepsIdsExactlyAsWritten() throws {
        let contents = try DaybookFile.decode(fixtureData())
        XCTAssertEqual(contents.events[0].id, "9f3c1a52-7b1e-4c9d-8f10-2a6d5e4b3c21", "Lowercase stays lowercase.")
        XCTAssertEqual(contents.events[1].id, "ABCDEF12-3456-7890-ABCD-EF1234567890", "Uppercase stays uppercase.")
        XCTAssertEqual(contents.events[2].id, "trip-without-minutes", "Not a UUID at all.")
        XCTAssertEqual(contents.tasks[0].id, "1b7e6c1a-0000-4000-8000-000000000001")
        XCTAssertEqual(contents.tasks[1].id, "1B7E6C1A-0000-4000-8000-000000000002")
    }

    func testFixtureFractionalAndWholeTimestamps() throws {
        let tasks = try DaybookFile.decode(fixtureData()).tasks
        XCTAssertEqual(Timestamp.format(tasks[0].assignedAt), "2026-10-29T13:00:00.000Z")
        XCTAssertEqual(Timestamp.format(tasks[1].assignedAt), "2026-09-01T08:15:30.000Z")
        XCTAssertEqual(Timestamp.format(tasks[2].assignedAt), "2026-10-20T09:00:00.000Z")
        XCTAssertEqual(Timestamp.format(try XCTUnwrap(tasks[2].completedAt)), "2026-10-23T17:45:12.250Z")
    }

    func testFixtureNullAndMissingFields() throws {
        let contents = try DaybookFile.decode(fixtureData())
        // Minutes null.
        XCTAssertTrue(contents.events[1].allDay)
        XCTAssertNil(contents.events[1].startMinutes)
        XCTAssertNil(contents.events[1].endMinutes)
        // Minutes absent.
        XCTAssertTrue(contents.events[2].allDay)
        XCTAssertNil(contents.events[2].startMinutes)
        XCTAssertNil(contents.events[2].endMinutes)
        // Notes absent on an event and a task, present on others.
        XCTAssertEqual(contents.events[1].notes, "")
        XCTAssertEqual(contents.events[0].notes, "Bring the insurance card")
        XCTAssertEqual(contents.tasks[1].notes, "")
        XCTAssertEqual(contents.tasks[0].notes, "Two pages, double spaced")
        // completedAt null and absent.
        XCTAssertNil(contents.tasks[0].completedAt)
        XCTAssertNil(contents.tasks[1].completedAt)
        // Text outside ASCII.
        XCTAssertEqual(contents.events[1].title, "写作业 ✏️")
    }

    func testFixtureEventsBehaveOnTheirDays() throws {
        let events = try DaybookFile.decode(fixtureData()).events
        func titles(_ day: String) -> [String] {
            Agenda.events(on: CalendarDay(string: day)!, from: events).map(\.title)
        }
        XCTAssertEqual(titles("2026-11-05"), ["Dentist"])
        XCTAssertEqual(titles("2026-11-07"), ["写作业 ✏️"])
        XCTAssertEqual(titles("2026-11-30"), ["Road trip"])
        XCTAssertEqual(titles("2026-12-02"), ["Road trip"])
        XCTAssertEqual(titles("2026-12-31"), ["Party"])
        XCTAssertEqual(titles("2027-01-01"), [], "The party ends exactly at midnight.")
        XCTAssertEqual(titles("2026-11-13"), ["Late show"])
        XCTAssertEqual(titles("2026-11-14"), ["Late show"])

        let dentist = events[0]
        XCTAssertEqual(dentist.timeLine(on: dentist.startDay, uses24Hour: false), "2:30 PM – 3:30 PM")
        let lateShow = events[4]
        XCTAssertEqual(lateShow.timeLine(on: lateShow.startDay, uses24Hour: false), "Starts 11:00 PM")
        XCTAssertEqual(lateShow.timeLine(on: lateShow.endDay, uses24Hour: false), "Ends 1:00 AM")
    }

    // MARK: - Round trip

    func testRoundTripIsExact() throws {
        let contents = try DaybookFile.decode(fixtureData())
        let exportedAt = try XCTUnwrap(Timestamp.parse("2026-11-01T18:30:00.000Z"))
        let bytes = try DaybookFile.encode(contents, exportedAt: exportedAt)
        XCTAssertEqual(try DaybookFile.decode(bytes), contents)
    }

    func testWrittenFileFollowsTheFormat() throws {
        let contents = try DaybookFile.decode(fixtureData())
        let exportedAt = try XCTUnwrap(Timestamp.parse("2026-11-01T18:30:00.000Z"))
        let bytes = try DaybookFile.encode(contents, exportedAt: exportedAt)
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        XCTAssertEqual(root["app"] as? String, "Daybook")
        XCTAssertEqual(root["version"] as? Int, 1)
        XCTAssertEqual(root["exportedAt"] as? String, "2026-11-01T18:30:00.000Z")

        let events = try XCTUnwrap(root["events"] as? [[String: Any]])
        XCTAssertEqual(events[0]["startDay"] as? String, "2026-11-05")
        XCTAssertEqual(events[0]["startMinutes"] as? Int, 870)
        XCTAssertEqual(events[0]["allDay"] as? Bool, false)
        XCTAssertTrue(events[1]["startMinutes"] is NSNull, "All-day writes null minutes.")

        let tasks = try XCTUnwrap(root["tasks"] as? [[String: Any]])
        XCTAssertEqual(tasks[0]["assignedAt"] as? String, "2026-10-29T13:00:00.000Z")
        XCTAssertEqual(tasks[1]["assignedAt"] as? String, "2026-09-01T08:15:30.000Z", "Writers always emit fractional seconds.")
        XCTAssertTrue(tasks[0]["completedAt"] is NSNull)
        XCTAssertEqual(tasks[2]["completedAt"] as? String, "2026-10-23T17:45:12.250Z")
    }

    // MARK: - What's accepted

    func testEmptyFileIsValid() throws {
        XCTAssertEqual(try decode(file()), DaybookContents())
    }

    func testExportedAtIsNotRequired() throws {
        XCTAssertEqual(try decode(#"{"app":"Daybook","version":1,"events":[],"tasks":[]}"#), DaybookContents())
    }

    func testUnknownFieldsAreIgnoredAtEveryLevel() throws {
        let contents = try decode("""
        {"app":"Daybook","version":1,"future":{"a":[1,2]},
         "events":[{"id":"e","title":"T","extra":[1],"allDay":true,"startDay":"2026-11-05","endDay":"2026-11-05"}],
         "tasks":[{"id":"t","title":"T","extra":null,"assignedAt":"2026-10-29T13:00:00Z"}]}
        """)
        XCTAssertEqual(contents.events.count, 1)
        XCTAssertEqual(contents.tasks.count, 1)
    }

    func testDuplicateIdsKeepTheFirst() throws {
        let contents = try decode(file(
            events: """
            [{"id":"e","title":"First","allDay":true,"startDay":"2026-11-05","endDay":"2026-11-05"},
             {"id":"e","title":"Second","allDay":true,"startDay":"2026-11-06","endDay":"2026-11-06"},
             {"id":"E","title":"Different case, different id","allDay":true,"startDay":"2026-11-07","endDay":"2026-11-07"}]
            """,
            tasks: """
            [{"id":"t","title":"First","assignedAt":"2026-10-29T13:00:00Z"},
             {"id":"t","title":"Second","assignedAt":"2026-10-30T13:00:00Z"}]
            """))
        XCTAssertEqual(contents.events.map(\.title), ["First", "Different case, different id"])
        XCTAssertEqual(contents.tasks.map(\.title), ["First"])
    }

    func testAnEventAndATaskMayShareAnId() throws {
        let contents = try decode(file(
            events: #"[{"id":"same","title":"E","allDay":true,"startDay":"2026-11-05","endDay":"2026-11-05"}]"#,
            tasks: #"[{"id":"same","title":"T","assignedAt":"2026-10-29T13:00:00Z"}]"#))
        XCTAssertEqual(contents.events.count, 1)
        XCTAssertEqual(contents.tasks.count, 1)
    }

    func testNullNotesAreEmpty() throws {
        let contents = try decode(file(
            events: #"[{"id":"e","title":"T","notes":null,"allDay":true,"startDay":"2026-11-05","endDay":"2026-11-05"}]"#,
            tasks: #"[{"id":"t","title":"T","notes":null,"assignedAt":"2026-10-29T13:00:00Z"}]"#))
        XCTAssertEqual(contents.events[0].notes, "")
        XCTAssertEqual(contents.tasks[0].notes, "")
    }

    func testAllDayFlagIsInferredWhenAbsent() throws {
        let contents = try decode(file(events: """
        [{"id":"a","title":"T","startDay":"2026-11-05","endDay":"2026-11-05"},
         {"id":"b","title":"T","startDay":"2026-11-05","startMinutes":60,"endDay":"2026-11-05","endMinutes":120}]
        """))
        XCTAssertTrue(contents.events[0].allDay)
        XCTAssertFalse(contents.events[1].allDay)
    }

    func testAllDayEventIgnoresItsValidMinutes() throws {
        let contents = try decode(file(events: """
        [{"id":"a","title":"T","allDay":true,"startDay":"2026-11-05","startMinutes":60,"endDay":"2026-11-05","endMinutes":120}]
        """))
        XCTAssertNil(contents.events[0].startMinutes)
        XCTAssertNil(contents.events[0].endMinutes)
    }

    func testTimedEventMissingMinutesStillMakesSense() throws {
        let contents = try decode(file(events: """
        [{"id":"none","title":"T","allDay":false,"startDay":"2026-11-05","endDay":"2026-11-05"},
         {"id":"start","title":"T","allDay":false,"startDay":"2026-11-05","startMinutes":600,"endDay":"2026-11-05"},
         {"id":"end","title":"T","allDay":false,"startDay":"2026-11-05","endDay":"2026-11-05","endMinutes":600}]
        """))
        XCTAssertTrue(contents.events[0].allDay, "No times at all: all-day.")
        XCTAssertEqual(contents.events[1].startMinutes, 600)
        XCTAssertEqual(contents.events[1].endMinutes, 1_439)
        XCTAssertEqual(contents.events[2].startMinutes, 0)
        XCTAssertEqual(contents.events[2].endMinutes, 600)
    }

    func testBoundaryMinutesAreValid() throws {
        let contents = try decode(file(events: """
        [{"id":"a","title":"T","allDay":false,"startDay":"2026-11-05","startMinutes":0,"endDay":"2026-11-05","endMinutes":1439},
         {"id":"b","title":"T","allDay":false,"startDay":"2026-11-05","startMinutes":600,"endDay":"2026-11-05","endMinutes":600}]
        """))
        XCTAssertEqual(contents.events.count, 2)
    }

    func testLaterDayMayEndAtAnEarlierClockTime() throws {
        let contents = try decode(file(events: """
        [{"id":"a","title":"T","allDay":false,"startDay":"2026-11-05","startMinutes":1380,"endDay":"2026-11-06","endMinutes":60}]
        """))
        XCTAssertEqual(contents.events.count, 1)
    }

    // MARK: - What's rejected

    func testInvalidFilesAreRejected() {
        let validEvent = #"{"id":"e","title":"T","allDay":false,"startDay":"2026-11-05","startMinutes":60,"endDay":"2026-11-05","endMinutes":120}"#
        let validTask = #"{"id":"t","title":"T","assignedAt":"2026-10-29T13:00:00Z"}"#
        let bad: [(String, String)] = [
            ("empty", ""),
            ("not JSON", "hello"),
            ("cut short", #"{"app":"Daybook","version":1,"events":["#),
            ("an array", "[]"),
            ("null", "null"),
            ("no app", #"{"version":1,"events":[],"tasks":[]}"#),
            ("wrong app", #"{"app":"Calendar","version":1,"events":[],"tasks":[]}"#),
            ("app case", #"{"app":"daybook","version":1,"events":[],"tasks":[]}"#),
            ("no version", #"{"app":"Daybook","events":[],"tasks":[]}"#),
            ("future version", #"{"app":"Daybook","version":2,"events":[],"tasks":[]}"#),
            ("string version", #"{"app":"Daybook","version":"1","events":[],"tasks":[]}"#),
            ("no events", #"{"app":"Daybook","version":1,"tasks":[]}"#),
            ("no tasks", #"{"app":"Daybook","version":1,"events":[]}"#),
            ("null events", #"{"app":"Daybook","version":1,"events":null,"tasks":[]}"#),
            ("events not an array", #"{"app":"Daybook","version":1,"events":{},"tasks":[]}"#),
            ("event not an object", file(events: "[1]")),
            ("event no id", file(events: #"[{"title":"T","startDay":"2026-11-05","endDay":"2026-11-05"}]"#)),
            ("event numeric id", file(events: #"[{"id":5,"title":"T","startDay":"2026-11-05","endDay":"2026-11-05"}]"#)),
            ("event no title", file(events: #"[{"id":"e","startDay":"2026-11-05","endDay":"2026-11-05"}]"#)),
            ("event null title", file(events: #"[{"id":"e","title":null,"startDay":"2026-11-05","endDay":"2026-11-05"}]"#)),
            ("event numeric notes", file(events: #"[{"id":"e","title":"T","notes":5,"startDay":"2026-11-05","endDay":"2026-11-05"}]"#)),
            ("event no start", file(events: #"[{"id":"e","title":"T","endDay":"2026-11-05"}]"#)),
            ("event no end", file(events: #"[{"id":"e","title":"T","startDay":"2026-11-05"}]"#)),
            ("bad start", file(events: #"[{"id":"e","title":"T","startDay":"2026-02-30","endDay":"2026-11-05"}]"#)),
            ("bad end", file(events: #"[{"id":"e","title":"T","startDay":"2026-11-05","endDay":"11/05/2026"}]"#)),
            ("end before start", file(events: #"[{"id":"e","title":"T","startDay":"2026-11-05","endDay":"2026-11-04"}]"#)),
            ("minutes too big", file(events: #"[{"id":"e","title":"T","startDay":"2026-11-05","startMinutes":1440,"endDay":"2026-11-05"}]"#)),
            ("minutes negative", file(events: #"[{"id":"e","title":"T","startDay":"2026-11-05","startMinutes":-1,"endDay":"2026-11-05"}]"#)),
            ("end minutes too big", file(events: #"[{"id":"e","title":"T","startDay":"2026-11-05","endDay":"2026-11-06","endMinutes":2000}]"#)),
            ("minutes a string", file(events: #"[{"id":"e","title":"T","startDay":"2026-11-05","startMinutes":"60","endDay":"2026-11-05"}]"#)),
            ("minutes a fraction", file(events: #"[{"id":"e","title":"T","startDay":"2026-11-05","startMinutes":60.5,"endDay":"2026-11-05"}]"#)),
            ("same day ends before it starts", file(events: #"[{"id":"e","title":"T","startDay":"2026-11-05","startMinutes":120,"endDay":"2026-11-05","endMinutes":60}]"#)),
            ("allDay not a bool", file(events: #"[{"id":"e","title":"T","allDay":"yes","startDay":"2026-11-05","endDay":"2026-11-05"}]"#)),
            ("task not an object", file(tasks: #"["t"]"#)),
            ("task no id", file(tasks: #"[{"title":"T","assignedAt":"2026-10-29T13:00:00Z"}]"#)),
            ("task no title", file(tasks: #"[{"id":"t","assignedAt":"2026-10-29T13:00:00Z"}]"#)),
            ("task no assignedAt", file(tasks: #"[{"id":"t","title":"T"}]"#)),
            ("task null assignedAt", file(tasks: #"[{"id":"t","title":"T","assignedAt":null}]"#)),
            ("task bad assignedAt", file(tasks: #"[{"id":"t","title":"T","assignedAt":"yesterday"}]"#)),
            ("task date-only assignedAt", file(tasks: #"[{"id":"t","title":"T","assignedAt":"2026-10-29"}]"#)),
            ("task numeric assignedAt", file(tasks: #"[{"id":"t","title":"T","assignedAt":1762021800}]"#)),
            ("task bad completedAt", file(tasks: #"[{"id":"t","title":"T","assignedAt":"2026-10-29T13:00:00Z","completedAt":"soon"}]"#)),
            // One bad item among good ones still rejects the whole file.
            ("one bad event among good", file(events: "[\(validEvent),{}]", tasks: "[\(validTask)]")),
            ("one bad task among good", file(events: "[\(validEvent)]", tasks: "[\(validTask),{}]")),
        ]
        for (name, json) in bad {
            XCTAssertThrowsError(try decode(json), name)
        }
        XCTAssertNoThrow(try decode(file(events: "[\(validEvent)]", tasks: "[\(validTask)]")), "The good pieces are good on their own.")
    }

    /// Review L1. A backup whose instants an offset carries past what the format can write is rejected whole, as the
    /// website does, so a Replace can't leave a store the next launch can't read.
    func testInstantsPastWhatTheFormatCanWriteRejectTheFile() throws {
        let tooEarly = file(tasks: #"[{"id":"t","title":"T","assignedAt":"0000-01-01T00:00:00.000+01:00"}]"#)
        let tooLate = file(tasks: #"[{"id":"t","title":"T","assignedAt":"2026-10-29T13:00:00Z","completedAt":"9999-12-31T23:30:00.000-01:00"}]"#)
        XCTAssertThrowsError(try decode(tooEarly))
        XCTAssertThrowsError(try decode(tooLate))

        let edges = try decode(file(tasks: #"[{"id":"t","title":"T","assignedAt":"0001-01-01T00:00:00Z","completedAt":"9998-12-31T23:59:59.999Z"}]"#))
        let written = try DaybookFile.encode(edges, exportedAt: Date(timeIntervalSince1970: 0))
        XCTAssertEqual(try DaybookFile.decode(written), edges, "The very edges write and read back.")
    }
}
