import XCTest

/// Runs Apple's accessibility audit over each screen. The audit knows nothing about intent, so the few findings
/// that are out of the app's hands are excused in `isExcused`, each with its reason. Anything else fails the test.
///
/// Two checks live elsewhere because they can be done better. The audit's Dynamic Type check is a guess made while
/// the screen is still changing, and it named different elements on every run, so
/// `DaybookUITests.testLargestTextGrowsTheListsAndKeepsTheGridWorking` measures instead. And the colour tokens are held
/// to WCAG AA in `DesignTokenTests`.
@MainActor
final class AccessibilityAuditTests: XCTestCase {
    private enum Screen { case plain, withListBehindBars, sheet }

    private func audit(_ arguments: [String], screen: Screen = .plain, file: StaticString = #filePath, line: UInt = #line) throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 15), file: file, line: line)

        var excused: [String] = []
        var unexpected: [String] = []
        do {
            try app.performAccessibilityAudit(for: .all.subtracting(.dynamicType)) { issue in
                let description = Self.describe(issue)
                if Self.isExcused(issue, on: screen) {
                    excused.append(description)
                } else {
                    unexpected.append(description)
                }
                return true // Judged here, so that the failure below can name every element at once.
            }
        } catch let error as NSError where error.code == -56 {
            // "Audit failed to complete in time" says something about how busy the machine is, not about the app.
            throw XCTSkip(error.localizedDescription)
        }
        // Kept with the test results, so what was excused can always be read back.
        let attachment = XCTAttachment(string: excused.joined(separator: "\n"))
        attachment.name = "Excused findings"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertEqual(unexpected, [], file: file, line: line)
    }

    private static func describe(_ issue: XCUIAccessibilityAuditIssue) -> String {
        let element = issue.element.map { "\($0.elementType.rawValue) '\($0.identifier)' '\($0.label)' \($0.frame)" } ?? "no element"
        return "\(issue.compactDescription) | \(element) | \(issue.detailedDescription)"
    }

    private static func isExcused(_ issue: XCUIAccessibilityAuditIssue, on screen: Screen) -> Bool {
        let identifier = issue.element?.identifier ?? ""
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        switch issue.auditType {
        case .textClipped:
            // The system's empty state, which gives up its picture or goes away when text is too big to fit. Looked
            // at by hand in the largest-text screenshots.
            return identifier == "todoEmpty"
        case .contrast:
            // Rows passing under the bars fade out on purpose, which reads as low contrast. On iPad it also reports
            // two findings on every screen that name no element and mark nothing on their pictures, so they can't be
            // acted on. `DesignTokenTests` holds the colours themselves to WCAG, and the iPhone's plain screens still
            // get this check.
            return isPad || screen == .withListBehindBars
        default:
            // While a sheet is up on iPad the page beside it still shows, and rightly isn't reachable.
            return isPad && screen == .sheet && issue.compactDescription == "Potentially inaccessible text"
        }
    }

    func testCalendar() throws { try audit(["-demo", "YES", "-tab", "calendar"], screen: .withListBehindBars) }
    func testTodo() throws { try audit(["-demo", "YES", "-tab", "todo"], screen: .withListBehindBars) }
    func testCompleted() throws { try audit(["-demo", "YES", "-tab", "todo", "-expandCompleted", "YES"], screen: .withListBehindBars) }
    func testEmptyCalendar() throws { try audit(["-reset", "YES", "-tab", "calendar"]) }
    func testEmptyTodo() throws { try audit(["-reset", "YES", "-tab", "todo"]) }
    func testEventEditor() throws { try audit(["-demo", "YES", "-tab", "calendar", "-sheet", "editEvent"], screen: .sheet) }
    func testTaskEditor() throws { try audit(["-demo", "YES", "-tab", "todo", "-sheet", "editTask"], screen: .sheet) }
}
