import UIKit
import XCTest

/// The real flows, end to end, on a real app launch. Each test starts from empty data unless it says otherwise.
@MainActor
final class DaybookUITests: XCTestCase {
    /// Generous, because the tests may share the machine. A wait ends as soon as its condition is met.
    private let timeout: TimeInterval = 15

    /// Every failure keeps a picture of the screen, because what was on it is usually the answer.
    nonisolated override func record(_ issue: XCTIssue) {
        var issue = issue
        if Thread.isMainThread {
            let png = MainActor.assumeIsolated { XCUIScreen.main.screenshot().pngRepresentation }
            let picture = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
            picture.name = "Screen at failure"
            picture.lifetime = .keepAlways
            issue.add(picture)
        }
        super.record(issue)
    }

    // MARK: - Helpers

    private func launch(_ extra: [String] = [], reset: Bool = true, tab: String = "calendar") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // Toasts stay up longer here so a busy machine can't miss them. Unit tests cover the real 5 seconds.
        app.launchArguments = (reset ? ["-reset", "YES"] : []) + ["-tab", tab, "-toastSeconds", "45"] + extra
        app.launch()
        return app
    }

    private func iso(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    private var todayID: String { "day-\(iso(Date()))" }

    private func monthTitle(for date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        let names = ["January", "February", "March", "April", "May", "June", "July",
                     "August", "September", "October", "November", "December"]
        let parts = calendar.dateComponents([.year, .month], from: date)
        return "\(names[parts.month! - 1]) \(parts.year!)"
    }

    private func date(monthsFromNow months: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return calendar.date(byAdding: .month, value: months, to: calendar.dateInterval(of: .month, for: Date())!.start)!
    }

    /// A text input by identifier, whichever of text field or text view it is underneath.
    private func input(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Anything on screen whose accessibility label contains the text.
    private func element(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func assertAppears(_ element: XCUIElement, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Expected to appear: \(message.isEmpty ? element.debugDescription : message)", file: file, line: line)
    }

    private func assertGone(_ element: XCUIElement, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: timeout), .completed, "Expected to go away: \(message)", file: file, line: line)
    }

    /// Being there isn't the same as being reachable: a button still exists underneath a sheet covering it.
    private func assertHittable(_ element: XCUIElement, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
        let reachable = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: element)
        XCTAssertEqual(XCTWaiter.wait(for: [reachable], timeout: timeout * 2), .completed, "Expected to be reachable: \(message)", file: file, line: line)
    }

    private func assertLabel(_ element: XCUIElement, contains text: String, file: StaticString = #filePath, line: UInt = #line) {
        let matches = expectation(for: NSPredicate(format: "label CONTAINS %@", text), evaluatedWith: element)
        XCTAssertEqual(XCTWaiter.wait(for: [matches], timeout: timeout), .completed, "\(element.label) should contain \(text)", file: file, line: line)
    }

    /// Taps and waits for the result, tapping again if the touch was lost. The system ignores touches while a
    /// sheet finishes sliding away or a list is mid-animation, and a busy machine stretches those moments out.
    private func tap(_ element: XCUIElement, until result: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<3 {
            if element.waitForExistence(timeout: timeout / 3), element.isHittable { element.tap() }
            if result.waitForExistence(timeout: timeout / 3) { return }
        }
        XCTFail("Tapping \(element.debugDescription) never showed \(result.debugDescription)", file: file, line: line)
    }

    private func addEvent(_ app: XCUIApplication, title: String) {
        let field = input(app, "eventTitleField")
        tap(app.buttons["newEvent"], until: field)
        field.waitUntilFocused()
        app.typeText(title)
        app.buttons["saveEditor"].tap()
        assertGone(field, "the sheet")
    }

    private func addTask(_ app: XCUIApplication, title: String) {
        let field = input(app, "addTaskField")
        if !field.hasFocus { field.tap() }
        field.waitUntilFocused()
        app.typeText(title + "\n")
    }

    /// How many pixels are drawn in the strip under a day's number, where its dot goes. Zero means no dot. The
    /// accessibility label only reports what the app believes, so this looks at what is really on screen.
    private func dotPixels(_ day: XCUIElement, file: StaticString = #filePath, line: UInt = #line) -> Int {
        guard let image = day.screenshot().image.cgImage else {
            XCTFail("No screenshot of \(day.identifier)", file: file, line: line)
            return 0
        }
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                    bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        // The bottom of the cell, below the disc. The strip's far corner is plain background.
        let firstRow = Int(Double(height) * 0.82)
        func pixel(_ x: Int, _ y: Int) -> [Int] {
            let start = (y * width + x) * 4
            return pixels[start..<(start + 3)].map(Int.init)
        }
        let background = pixel(0, firstRow)
        var count = 0
        for y in firstRow..<height {
            for x in 0..<width where zip(pixel(x, y), background).contains(where: { abs($0 - $1) > 40 }) {
                count += 1
            }
        }
        return count
    }

    /// The darkest grey drawn in the top of a day's cell, where its number is, as 0 to 255. Antialiasing only makes
    /// edges lighter, so the darkest pixel is the number's own colour.
    private func numberGrey(_ day: XCUIElement, file: StaticString = #filePath, line: UInt = #line) -> Int {
        guard let image = day.screenshot().image.cgImage else {
            XCTFail("No screenshot of \(day.identifier)", file: file, line: line)
            return 0
        }
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                    bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        var darkest = 255
        for y in 0..<Int(Double(height) * 0.75) {
            for x in 0..<width {
                let start = (y * width + x) * 4
                darkest = min(darkest, (Int(pixels[start]) + Int(pixels[start + 1]) + Int(pixels[start + 2])) / 3)
            }
        }
        return darkest
    }

    private func assertHasDot(_ day: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(timeout)
        while dotPixels(day, file: file, line: line) == 0, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        XCTAssertGreaterThan(dotPixels(day, file: file, line: line), 0, "\(day.identifier) should show a dot", file: file, line: line)
    }

    /// Keeps a picture of the screen with the test results, for states a launch argument can't reach.
    private func keepScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Reveals the Delete action of the row holding this text and uses it. A long swipe may have already
    /// deleted the row. The swipe has to start on the whole cell: on a short title it would read as a tap.
    private func swipeToDelete(_ app: XCUIApplication, rowContaining text: String) {
        let cell = app.cells.containing(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: timeout))
        // A slow swipe on a busy machine can read as a nudge, so it gets more than one go.
        for _ in 0..<3 where cell.exists {
            cell.swipeLeft()
            let delete = app.buttons["Delete"]
            if delete.waitForExistence(timeout: 2) {
                keepScreenshot(named: "swipe-actions")
                delete.tap()
                return
            }
        }
    }

    /// Taps at the far end of a text input, so typing appends.
    private func tapEnd(of field: XCUIElement) {
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        field.waitUntilFocused()
    }

    private func todoTabBarButton(_ app: XCUIApplication) -> XCUIElement { app.tabBars.buttons["To-Do"] }

    // MARK: - Calendar

    func testEmptyStates() {
        let app = launch()
        assertAppears(app.staticTexts["No events"])
        assertAppears(element(app, containing: "Today · "))
        XCTAssertFalse(app.buttons[todayID].label.contains("event"), "No events, no dot.")
        if todoTabBarButton(app).exists { todoTabBarButton(app).tap() }
        assertAppears(app.staticTexts["Nothing to do"])
        assertAppears(app.staticTexts["Add a task below."])
    }

    func testAddEventShowsInAgendaWithADot() {
        let app = launch()
        XCTAssertFalse(app.buttons[todayID].label.contains("event"))
        XCTAssertEqual(dotPixels(app.buttons[todayID]), 0, "No events, no dot.")

        app.buttons["newEvent"].tap()
        let field = input(app, "eventTitleField")
        assertAppears(field)
        assertAppears(app.staticTexts["New Event"])
        XCTAssertFalse(app.buttons["saveEditor"].isEnabled, "Add is disabled while the title is blank.")
        field.waitUntilFocused()

        app.typeText("   ")
        XCTAssertFalse(app.buttons["saveEditor"].isEnabled, "Spaces are still blank.")
        app.typeText("Dentist")
        XCTAssertTrue(app.buttons["saveEditor"].isEnabled)
        XCTAssertEqual(app.buttons["saveEditor"].label, "Add")
        app.buttons["saveEditor"].tap()
        assertGone(field, "the sheet")

        let row = app.buttons["agendaRow"]
        assertAppears(row)
        assertLabel(row, contains: "Dentist")
        XCTAssertFalse(app.staticTexts["No events"].exists)
        assertLabel(app.buttons[todayID], contains: "1 event")
        assertHasDot(app.buttons[todayID])
        let oneDot = dotPixels(app.buttons[todayID])

        addEvent(app, title: "Second")
        assertLabel(app.buttons[todayID], contains: "2 events")
        assertHasDot(app.buttons[todayID])
        XCTAssertEqual(dotPixels(app.buttons[todayID]), oneDot, "One dot, never more, however many events.")
    }

    func testCancelAddsNothing() {
        let app = launch()
        app.buttons["newEvent"].tap()
        let field = input(app, "eventTitleField")
        assertAppears(field)
        field.waitUntilFocused()
        app.typeText("Never mind")
        app.buttons["cancelEditor"].tap()
        assertGone(field, "the sheet")
        assertAppears(app.staticTexts["No events"])
    }

    func testEditEvent() {
        let app = launch()
        addEvent(app, title: "Dentist")

        let field = input(app, "eventTitleField")
        tap(app.buttons["agendaRow"], until: field)
        assertAppears(app.staticTexts["Edit Event"])
        XCTAssertEqual(app.buttons["saveEditor"].label, "Save")
        XCTAssertEqual(field.value as? String, "Dentist")

        tapEnd(of: field)
        app.typeText(" appointment")
        app.buttons["saveEditor"].tap()
        assertGone(field, "the sheet")
        assertLabel(app.buttons["agendaRow"], contains: "Dentist appointment")
    }

    func testAllDaySwitchHidesTheTimeAndShowsAllDay() {
        let app = launch()
        app.buttons["newEvent"].tap()
        let field = input(app, "eventTitleField")
        assertAppears(field)
        field.waitUntilFocused()
        app.typeText("Holiday")

        app.switches["allDaySwitch"].switches.firstMatch.tap()
        app.buttons["saveEditor"].tap()
        assertGone(field, "the sheet")
        assertLabel(app.buttons["agendaRow"], contains: "All day")
    }

    func testDeleteEventAndUndo() {
        let app = launch()
        addEvent(app, title: "Dentist")
        let row = app.buttons["agendaRow"]
        assertAppears(row)

        swipeToDelete(app, rowContaining: "Dentist")
        assertAppears(app.staticTexts["Event deleted"])
        assertAppears(app.staticTexts["No events"])
        XCTAssertFalse(app.buttons[todayID].label.contains("event"), "The dot goes too.")
        XCTAssertEqual(dotPixels(app.buttons[todayID]), 0, "The dot goes too.")

        tap(app.buttons["toastUndo"], until: row)
        assertLabel(row, contains: "Dentist")
        assertLabel(app.buttons[todayID], contains: "1 event")
        assertHasDot(app.buttons[todayID])
        assertGone(app.staticTexts["Event deleted"], "the toast")
    }

    func testDeleteEventFromTheEditorAndUndo() {
        let app = launch()
        addEvent(app, title: "Dentist")
        let delete = app.buttons["deleteEvent"]
        tap(app.buttons["agendaRow"], until: delete)
        XCTAssertEqual(delete.label, "Delete Event")
        delete.tap()
        assertGone(delete, "the sheet")
        assertAppears(app.staticTexts["Event deleted"])
        assertAppears(app.staticTexts["No events"])

        tap(app.buttons["toastUndo"], until: app.buttons["agendaRow"])
        assertLabel(app.buttons["agendaRow"], contains: "Dentist")
    }

    func testChangeMonthAndReturnWithToday() {
        let app = launch()
        let title = app.staticTexts["monthTitle"]
        assertAppears(title)
        XCTAssertEqual(title.label, monthTitle(for: Date()))
        assertLabel(app.staticTexts["agendaHeader"], contains: "Today · ")

        // Forward with the chevron: the 1st gets selected.
        app.buttons["nextMonth"].tap()
        assertLabel(title, contains: monthTitle(for: date(monthsFromNow: 1)))
        let firstOfNext = "day-\(iso(date(monthsFromNow: 1)))"
        XCTAssertTrue(app.buttons[firstOfNext].waitForExistence(timeout: timeout))
        XCTAssertTrue(app.buttons[firstOfNext].isSelected)
        XCTAssertFalse(app.staticTexts["agendaHeader"].label.contains("Today"))

        // And back with Today.
        app.buttons["todayButton"].tap()
        assertLabel(title, contains: monthTitle(for: Date()))
        assertLabel(app.staticTexts["agendaHeader"], contains: "Today · ")
        XCTAssertTrue(app.buttons[todayID].waitForExistence(timeout: timeout))
        XCTAssertTrue(app.buttons[todayID].isSelected)

        // Backward with the chevron, and forward again lands on today, not the 1st.
        app.buttons["previousMonth"].tap()
        assertLabel(title, contains: monthTitle(for: date(monthsFromNow: -1)))
        app.buttons["nextMonth"].tap()
        assertLabel(title, contains: monthTitle(for: Date()))
        assertLabel(app.staticTexts["agendaHeader"], contains: "Today · ")
    }

    func testSwipeChangesMonth() {
        let app = launch()
        let title = app.staticTexts["monthTitle"]
        assertAppears(title)
        app.buttons[todayID].swipeLeft()
        assertLabel(title, contains: monthTitle(for: date(monthsFromNow: 1)))
        let firstOfNext = app.buttons["day-\(iso(date(monthsFromNow: 1)))"]
        XCTAssertTrue(firstOfNext.waitForExistence(timeout: timeout))
        firstOfNext.swipeRight()
        assertLabel(title, contains: monthTitle(for: Date()))
        assertLabel(app.staticTexts["agendaHeader"], contains: "Today · ")
    }

    func testAdjacentMonthDayMovesToThatMonth() throws {
        let app = launch(["-day", "2026-11-18"])
        let title = app.staticTexts["monthTitle"]
        assertLabel(title, contains: "November 2026")

        // December 5 sits in the grid's last row in November, whichever day the week starts on.
        let adjacent = app.buttons["day-2026-12-05"]
        XCTAssertTrue(adjacent.waitForExistence(timeout: timeout))
        adjacent.tap()
        assertLabel(title, contains: "December 2026")
        assertLabel(app.staticTexts["agendaHeader"], contains: "December 5")
        XCTAssertTrue(app.buttons["day-2026-12-05"].isSelected, "That day, not reset to the 1st.")
    }

    /// Review L2: days from the adjacent months are drawn in label-2 (#6E6E73 in light mode), not label-3 (#8E8E93),
    /// which is under 4.5:1. Measured on screen, against an ordinary day of the month in the primary label colour.
    func testAdjacentMonthNumbersAreLabelTwo() {
        let app = launch(["-day", "2026-11-18"])
        let adjacent = app.buttons["day-2026-12-05"]
        let ordinary = app.buttons["day-2026-11-11"]
        XCTAssertTrue(adjacent.waitForExistence(timeout: timeout))
        XCTAssertLessThan(numberGrey(ordinary), 70, "An ordinary day is the primary label.")
        let grey = numberGrey(adjacent)
        XCTAssertTrue((95...125).contains(grey), "Adjacent day drawn at grey \(grey): label-2 is 110, label-3 would be 142.")
    }

    func testTodayJumpsCleanlyFromFarAway() {
        let app = launch(["-day", "2041-06-15"])
        let title = app.staticTexts["monthTitle"]
        assertLabel(title, contains: "June 2041")
        XCTAssertTrue(app.buttons["day-2041-06-15"].waitForExistence(timeout: timeout))

        app.buttons["todayButton"].tap()
        assertLabel(title, contains: monthTitle(for: Date()))
        XCTAssertTrue(app.buttons[todayID].waitForExistence(timeout: timeout), "The grid really moved, not just the title.")
        XCTAssertTrue(app.buttons[todayID].isHittable)
        XCTAssertTrue(app.buttons[todayID].isSelected)
    }

    func testRotationKeepsTheMonthPageAligned() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "The iPhone layout is portrait only.")
        let app = launch(["-demo", "YES"])
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        let today = app.buttons[todayID]
        assertAppears(today)

        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait, .landscapeRight, .portrait] {
            XCUIDevice.shared.orientation = orientation
            let settled = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: today)
            XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: timeout), .completed)

            // A page left between two positions would put the day between two columns.
            let window = app.windows.firstMatch.frame
            let paneWidth = (window.width * 0.58).rounded()
            let column = (paneWidth - 16) / 7
            let position = (today.frame.minX - 8) / column
            XCTAssertEqual(position, position.rounded(), accuracy: 0.05, "at \(orientation.rawValue), x = \(today.frame.minX)")
            XCTAssertLessThan(today.frame.maxX, paneWidth)
        }
    }

    /// The two panes on iPad, turned on their side: real screenshots for review, since nothing but a UI test can
    /// rotate a simulator. Tools/landscape-shots.sh exports them from the results.
    func testLandscapeLayouts() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "The iPhone layout is portrait only.")
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft

        let states: [(name: String, arguments: [String])] = [
            ("calendar", ["-demo", "YES"]),
            ("messy", ["-messy", "YES"]),
            ("empty", ["-reset", "YES"]),
            ("completed", ["-demo", "YES", "-expandCompleted", "YES"]),
            ("sheet", ["-demo", "YES", "-sheet", "editEvent"]),
            ("task-sheet", ["-demo", "YES", "-sheet", "editTask"]),
            ("keyboard", ["-demo", "YES", "-focusAddTask", "YES"]),
            ("toast", ["-demo", "YES", "-toast", "task", "-toastSeconds", "60"]),
        ]
        for state in states {
            let app = launch(state.arguments, reset: false)
            let today = app.buttons[todayID]
            assertAppears(today)
            XCTAssertGreaterThan(app.windows.firstMatch.frame.width, app.windows.firstMatch.frame.height, "Really landscape.")
            // A sheet or keyboard needs a moment to arrive, and the screen should be still when it's captured.
            RunLoop.current.run(until: Date().addingTimeInterval(2.5))
            keepScreenshot(named: "landscape-\(state.name)")
            app.terminate()
        }
    }

    func testSelectingADayShowsItsAgenda() {
        let app = launch(["-day", "2026-11-18"])
        addEvent(app, title: "On the 18th")
        assertLabel(app.buttons["agendaRow"], contains: "On the 18th")
        tap(app.buttons["day-2026-11-19"], until: app.staticTexts["No events"])
        assertLabel(app.staticTexts["agendaHeader"], contains: "Thursday, November 19")
        app.buttons["day-2026-11-18"].tap()
        assertLabel(app.buttons["agendaRow"], contains: "On the 18th")
    }

    // MARK: - To-Do

    func testAddTaskSaysAssignedJustNow() {
        let app = launch(tab: "todo")
        assertAppears(app.staticTexts["Nothing to do"])

        addTask(app, title: "Finish the essay")
        assertAppears(app.staticTexts["Finish the essay"].firstMatch)
        assertAppears(app.staticTexts["Assigned just now"])
        assertAppears(app.staticTexts["1 open"])
        XCTAssertFalse(app.staticTexts["Nothing to do"].exists)
    }

    /// The whole point of this screen: the age line moves on by itself while the app sits open.
    func testAgeLineStaysCurrentWhileTheAppIsOpen() {
        let app = launch(tab: "todo")
        addTask(app, title: "Finish the essay")
        assertAppears(app.staticTexts["Assigned just now"])
        // The line can be up to 15 seconds late, on top of the minute itself. Give a busy machine room as well.
        XCTAssertTrue(app.staticTexts["Assigned 1 minute ago"].waitForExistence(timeout: 110), "The age line never moved on.")
    }

    func testReturnKeepsFocusSoSeveralCanBeTyped() {
        let app = launch(tab: "todo")
        let field = input(app, "addTaskField")
        field.tap()
        field.waitUntilFocused()
        app.typeText("First\n")
        assertAppears(app.staticTexts["First"].firstMatch)
        field.waitUntilFocused()
        XCTAssertFalse((field.value as? String ?? "").contains("First"), "The field empties.")
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists {
            XCTAssertLessThanOrEqual(field.frame.maxY, keyboard.frame.minY, "The bar rides above the keyboard.")
        }
        app.typeText("Second\n")
        assertAppears(app.staticTexts["Second"].firstMatch)
        field.waitUntilFocused()
        app.typeText("Third\n")
        assertAppears(app.staticTexts["3 open"])
    }

    func testBlankInputDoesNothing() {
        let app = launch(tab: "todo")
        let field = input(app, "addTaskField")
        field.tap()
        field.waitUntilFocused()
        app.typeText("\n")
        assertAppears(app.staticTexts["Nothing to do"])
        field.tap()
        field.waitUntilFocused()
        app.typeText("    \n")
        assertAppears(app.staticTexts["Nothing to do"])
        XCTAssertFalse(app.staticTexts["1 open"].exists)
    }

    func testCheckOffMovesToCompletedWithItsTookLine() {
        let app = launch(tab: "todo")
        addTask(app, title: "Finish the essay")

        let circle = app.buttons["Mark Finish the essay as done"]
        assertAppears(circle)
        circle.tap()
        assertAppears(app.staticTexts["All done"])
        assertAppears(app.buttons["completedHeader"])
        assertLabel(app.buttons["completedHeader"], contains: "Completed (1)")
        XCTAssertFalse(app.staticTexts["Finish the essay"].exists, "Completed starts collapsed.")

        let doneLine = app.staticTexts["doneLine"]
        tap(app.buttons["completedHeader"], until: doneLine)
        XCTAssertTrue(doneLine.label.hasPrefix("Done "), doneLine.label)
        XCTAssertTrue(doneLine.label.hasSuffix(" · took under a minute"), doneLine.label)
        assertAppears(app.staticTexts["Finish the essay"].firstMatch)
    }

    func testTappingAgainWithinTheMomentCancels() {
        // A longer moment than the real 0.9 seconds, so a busy machine can't miss it.
        let app = launch(["-settleSeconds", "4"], tab: "todo")
        addTask(app, title: "Essay")
        app.buttons["Mark Essay as done"].tap()
        assertAppears(app.buttons["Mark Essay as not done"])
        app.buttons["Mark Essay as not done"].tap()
        assertAppears(app.staticTexts["1 open"])

        // Well past the moment it would have moved.
        XCTAssertFalse(app.buttons["completedHeader"].waitForExistence(timeout: 6), "It never moved to Completed.")
        assertAppears(app.buttons["Mark Essay as done"])
    }

    func testReopenPutsItBackKeepingItsAge() {
        let app = launch(tab: "todo")
        addTask(app, title: "Essay")
        app.buttons["Mark Essay as done"].tap()
        assertAppears(app.buttons["completedHeader"])
        let filled = app.buttons["Mark Essay as not done"]
        tap(app.buttons["completedHeader"], until: filled)

        filled.tap()
        assertAppears(app.buttons["Mark Essay as done"])
        assertAppears(app.staticTexts["1 open"])
        assertAppears(app.staticTexts["Assigned just now"])
        XCTAssertFalse(app.buttons["completedHeader"].exists, "Completed is hidden when there are none.")
    }

    func testDeleteTaskAndUndo() {
        let app = launch(tab: "todo")
        addTask(app, title: "Essay")
        assertAppears(app.staticTexts["Essay"].firstMatch)

        swipeToDelete(app, rowContaining: "Essay")
        assertAppears(app.staticTexts["Task deleted"])
        assertAppears(app.staticTexts["Nothing to do"])

        tap(app.buttons["toastUndo"], until: app.staticTexts["Essay"].firstMatch)
        assertAppears(app.staticTexts["1 open"])
        assertGone(app.staticTexts["Task deleted"], "the toast")
    }

    func testEditTaskThenDeleteFromTheEditorAndUndo() {
        let app = launch(tab: "todo")
        addTask(app, title: "Essay")

        let field = input(app, "taskTitleField")
        tap(app.staticTexts["Essay"].firstMatch, until: field)
        assertAppears(app.staticTexts["Edit Task"])
        assertAppears(app.buttons["deleteTask"])
        tapEnd(of: field)
        app.typeText(" draft")
        app.buttons["saveEditor"].tap()
        assertAppears(app.staticTexts["Essay draft"].firstMatch)

        tap(app.staticTexts["Essay draft"].firstMatch, until: app.buttons["deleteTask"])
        app.buttons["deleteTask"].tap()
        assertAppears(app.staticTexts["Task deleted"])
        // The keyboard comes back as the sheet closes, carrying the toast with it, so the first touch can miss.
        tap(app.buttons["toastUndo"], until: app.staticTexts["Essay draft"].firstMatch)
    }

    func testNotesShowOnOneQuietLine() {
        let app = launch(tab: "todo")
        addTask(app, title: "Essay")
        let notes = input(app, "taskNotesField")
        tap(app.staticTexts["Essay"].firstMatch, until: notes)
        tapEnd(of: notes)
        app.typeText("Two pages")
        app.buttons["saveEditor"].tap()
        assertAppears(app.staticTexts["Two pages"].firstMatch)
        assertAppears(app.staticTexts["Assigned just now"])
    }

    func testClearCompletedAndUndo() {
        let app = launch(tab: "todo")
        addTask(app, title: "One")
        addTask(app, title: "Two")
        app.buttons["Mark One as done"].tap()
        assertAppears(app.buttons["completedHeader"])
        // Review D5: both are 44 pt targets, not just as wide as their words.
        XCTAssertGreaterThanOrEqual(app.buttons["clearCompleted"].frame.width, 44)

        tap(app.buttons["clearCompleted"], until: app.staticTexts["Completed tasks cleared"])
        XCTAssertGreaterThanOrEqual(app.buttons["toastUndo"].frame.width, 44)
        assertGone(app.buttons["completedHeader"], "the Completed section")
        assertAppears(app.staticTexts["1 open"])

        tap(app.buttons["toastUndo"], until: app.buttons["completedHeader"])
        assertLabel(app.buttons["completedHeader"], contains: "Completed (1)")
    }

    /// Review D2: typing several tasks in a row with the keyboard up, each new one lands in sight above the bar,
    /// not under the bar or the keyboard where it can't be seen until the keyboard goes away.
    func testEachTaskAddedWithTheKeyboardUpIsInSight() {
        let app = launch(["-demo", "YES"], tab: "todo")
        let field = input(app, "addTaskField")
        field.tap()
        field.waitUntilFocused()
        for title in ["Water the plants", "Call about the bike lock", "Buy a birthday card for Sam"] {
            app.typeText(title + "\n")
            let cell = app.cells.containing(.staticText, identifier: title).firstMatch
            assertAppears(cell, title)
            let inSight = expectation(for: NSPredicate { _, _ in
                MainActor.assumeIsolated { cell.isHittable && cell.frame.maxY <= field.frame.minY + 1 }
            }, evaluatedWith: nil)
            let result = XCTWaiter.wait(for: [inSight], timeout: 5)
            XCTAssertEqual(result, .completed, "\(title) ends at \(cell.frame.maxY), the bar's field starts at \(field.frame.minY)")
            field.waitUntilFocused()
        }
    }

    /// Review D6 (iPad): once the To-Do pane's own title has scrolled away, its bar shows a small `To-Do`, the way an
    /// iPhone's large title collapses into the bar, so the pane is never left without a title.
    func testTheIPadToDoPaneKeepsATitleWhenScrolled() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("The iPad layout only.") }
        let app = launch(["-messy", "YES"])
        let ownTitle = app.staticTexts["todoTitle"]
        assertAppears(ownTitle)
        let barTitle = app.navigationBars.staticTexts["To-Do"]
        XCTAssertFalse(barTitle.exists, "Not while the pane's own title is showing.")

        let list = app.collectionViews.containing(.staticText, identifier: "todoTitle").firstMatch
        for _ in 0..<3 where !barTitle.exists {
            list.swipeUp()
        }
        assertAppears(barTitle, "the small title in the To-Do pane's bar")
        keepScreenshot(named: "ipad-todo-scrolled")
    }

    // MARK: - Text size

    /// Spec: the grid may cap its numerals, the lists never. This measures the real thing on the real screens.
    func testLargestTextGrowsTheListsAndKeepsTheGridWorking() {
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

        /// How tall each element is on a fresh launch with these settings.
        func heights(_ arguments: [String], tab: String, of elements: (XCUIApplication) -> [XCUIElement]) -> [CGFloat] {
            let app = launch(["-demo", "YES"] + arguments, reset: false, tab: tab)
            let found = elements(app)
            found.forEach { assertAppears($0) }
            let measured = found.map(\.frame.height)
            app.terminate()
            return measured
        }

        // The calendar's lists: the header and a row of the agenda.
        let calendar: (XCUIApplication) -> [XCUIElement] = { [$0.staticTexts["agendaHeader"], $0.buttons["agendaRow"].firstMatch] }
        let ordinaryCalendar = heights([], tab: "calendar", of: calendar)
        let largestCalendar = heights(largest, tab: "calendar", of: calendar)
        for (big, ordinary) in zip(largestCalendar, ordinaryCalendar) {
            XCTAssertGreaterThan(big, ordinary * 1.5, "\(largestCalendar) against \(ordinaryCalendar)")
        }

        // The to-do list: the count, a title and an age line, the one thing that must always be readable.
        let todo: (XCUIApplication) -> [XCUIElement] = {
            [$0.staticTexts["taskSummary"], $0.staticTexts["Renew the library card"].firstMatch, $0.staticTexts["ageLine"].firstMatch]
        }
        let ordinaryTodo = heights([], tab: "todo", of: todo)
        let largestTodo = heights(largest, tab: "todo", of: todo)
        for (big, ordinary) in zip(largestTodo, ordinaryTodo) {
            XCTAssertGreaterThan(big, ordinary * 1.5, "\(largestTodo) against \(ordinaryTodo)")
        }

        // And the grid still works, in the layout where it scrolls away with the agenda.
        let app = launch(["-day", "2026-11-18"] + largest)
        let title = app.staticTexts["monthTitle"]
        assertLabel(title, contains: "November 2026")
        let day = app.buttons["day-2026-11-19"]
        assertAppears(day)
        XCTAssertTrue(day.isHittable, "The grid stays on screen.")
        tap(day, until: app.staticTexts["noEvents"].firstMatch)
        assertLabel(app.staticTexts["agendaHeader"], contains: "Thursday, November 19")
        app.buttons["nextMonth"].tap()
        assertLabel(title, contains: "December 2026")
    }

    // MARK: - Persistence

    func testQuitAndRelaunchKeepsTheData() {
        let app = launch()
        addEvent(app, title: "Dentist")
        if todoTabBarButton(app).exists { todoTabBarButton(app).tap() }
        addTask(app, title: "Essay")
        addTask(app, title: "Stamps")
        app.buttons["Mark Stamps as done"].tap()
        assertAppears(app.staticTexts["1 open"])

        app.terminate()

        let again = launch(reset: false)
        assertLabel(again.buttons["agendaRow"], contains: "Dentist")
        assertLabel(again.buttons[todayID], contains: "1 event")
        if todoTabBarButton(again).exists { todoTabBarButton(again).tap() }
        assertAppears(again.staticTexts["Essay"].firstMatch)
        assertAppears(again.staticTexts["1 open"])
        assertLabel(again.buttons["completedHeader"], contains: "Completed (1)")
        XCTAssertNil(again.alerts.firstMatch.exists ? again.alerts.firstMatch : nil, "A healthy store says nothing.")
    }

    func testCorruptStoreSaysSoOnceAndStartsEmpty() {
        let app = launch(["-corruptStore", "YES"], reset: false)
        let alert = app.alerts.firstMatch
        assertAppears(alert)
        XCTAssertTrue(alert.label.contains("couldn’t read"), alert.label)
        alert.buttons["OK"].firstMatch.tap()
        assertAppears(app.staticTexts["No events"])
        app.terminate()

        let again = launch(reset: false)
        assertAppears(again.staticTexts["No events"])
        XCTAssertFalse(again.alerts.firstMatch.waitForExistence(timeout: 1), "It says so once.")
    }

    // MARK: - Backup

    func testBackupMenuItemsExist() {
        let app = launch(tab: "todo")
        let menu = app.buttons["backupMenu"]
        assertAppears(menu)
        menu.tap()
        assertAppears(app.buttons["Export Backup…"])
        assertAppears(app.buttons["Import Backup…"])
        keepScreenshot(named: "backup-menu")
    }

    /// The whole trip through the system's own sheets: save a backup to Files, lose the data, bring it back.
    func testExportThenImportRoundTripThroughFiles() {
        let app = launch(tab: "todo")
        addTask(app, title: "Survives the trip")
        assertAppears(app.staticTexts["1 open"])

        app.buttons["backupMenu"].tap()
        assertAppears(app.buttons["Export Backup…"])
        app.buttons["Export Backup…"].tap()

        let save = app.buttons["Save"].firstMatch
        assertAppears(save, "the save sheet")
        // The sheet only offers a name field sometimes, so the name is really proven further down, in the browser.
        let fileName = app.textFields["DOCPicker.filenameTextField"]
        if fileName.exists {
            XCTAssertTrue((fileName.value as? String ?? "").hasPrefix("daybook-backup-\(iso(Date()))"), "\(fileName.value ?? "")")
        }
        save.tap()
        // A file from an earlier run already has this name.
        let replace = app.buttons["Replace"].firstMatch
        if replace.waitForExistence(timeout: 3) { replace.tap() }
        assertGone(save, "the save sheet")
        // The sheet shows a spinner where Save was while it writes, and only then goes away.
        assertHittable(app.buttons["backupMenu"], "the screen under the save sheet")

        swipeToDelete(app, rowContaining: "Survives the trip")
        assertAppears(app.staticTexts["Nothing to do"])

        app.buttons["backupMenu"].tap()
        assertAppears(app.buttons["Import Backup…"])
        app.buttons["Import Backup…"].tap()

        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "daybook-backup-\(iso(Date()))")).firstMatch
        if !file.waitForExistence(timeout: 5) {
            // The browser can open on Recents, which is empty until something has been opened. Go and find it.
            app.buttons["Browse"].firstMatch.tap()
            let onDevice = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "On My")).firstMatch
            assertAppears(onDevice, "the device's own storage in the file browser")
            onDevice.tap()
        }
        assertAppears(file, "the saved backup in the file browser")
        file.tap()

        let alert = app.alerts.firstMatch
        assertAppears(alert)
        assertAppears(alert.staticTexts["Replace everything here with 0 events and 1 task from this backup?"])
        alert.buttons["Replace"].firstMatch.tap()
        assertAppears(app.staticTexts["Survives the trip"].firstMatch)
        assertAppears(app.staticTexts["1 open"])
    }

    private var fixturePath: String {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Fixtures/daybook-sample.json").path
    }

    func testImportAsksFirstAndThenReplacesEverything() {
        let app = launch(["-importFile", fixturePath], tab: "todo")
        let alert = app.alerts.firstMatch
        assertAppears(alert)
        assertAppears(alert.staticTexts["Replace everything here with 5 events and 3 tasks from this backup?"])
        XCTAssertFalse(app.staticTexts["Finish the essay"].exists, "Nothing changes until confirmed.")

        alert.buttons["Replace"].firstMatch.tap()
        assertAppears(app.staticTexts["Finish the essay"].firstMatch)
        assertAppears(app.staticTexts["Reply to Coach"].firstMatch)
        assertAppears(app.staticTexts["2 open"])
        assertLabel(app.buttons["completedHeader"], contains: "Completed (1)")
    }

    func testImportCanBeCancelled() {
        let app = launch(["-demo", "YES", "-importFile", fixturePath], reset: false, tab: "todo")
        let alert = app.alerts.firstMatch
        assertAppears(alert)
        alert.buttons["Cancel"].firstMatch.tap()
        assertAppears(app.staticTexts["7 open"])
    }

    func testInvalidBackupIsRejectedAndChangesNothing() throws {
        let bad = FileManager.default.temporaryDirectory.appending(path: "not-a-daybook-\(UUID().uuidString).json")
        try Data(#"{"app":"Something else","version":1,"events":[],"tasks":[]}"#.utf8).write(to: bad)
        addTeardownBlock { try? FileManager.default.removeItem(at: bad) }

        let app = launch(["-demo", "YES", "-importFile", bad.path], reset: false, tab: "todo")
        let alert = app.alerts.firstMatch
        assertAppears(alert)
        XCTAssertTrue(alert.label.contains("This file isn’t a Daybook backup."), alert.label)
        alert.buttons["OK"].firstMatch.tap()
        assertAppears(app.staticTexts["7 open"])
    }
}

private extension XCUIElement {
    var hasFocus: Bool { (value(forKey: "hasKeyboardFocus") as? Bool) == true }

    /// Waits for this field to hold the keyboard focus, which `typeText` needs.
    func waitUntilFocused(timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) {
        let focused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: self)
        XCTAssertEqual(XCTWaiter.wait(for: [focused], timeout: timeout), .completed, "\(self) never got keyboard focus", file: file, line: line)
    }
}
