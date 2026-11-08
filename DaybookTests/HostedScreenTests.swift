import SwiftUI
import UIKit
import XCTest
@testable import Daybook

/// The real screens, hosted in a window of their own on a throwaway store, for what only shows in the live views.
///
/// Review L3: an iPad window that changes between one screen and two (a resize, Split View) rebuilds both screens.
/// What is open on screen lives above them in `Presentation`, so an open editor, and what was typed into it, survive.
@MainActor
final class HostedScreenTests: XCTestCase {
    private var window: UIWindow?
    private var store: DaybookStore?

    func testAnOpenEventEditorAndItsTitleSurviveAWidthChange() async throws {
        let (host, presentation, navigator) = try show()
        presentation.eventSheet = .new(navigator.selected)
        let sheet = try await presented(by: host)
        let title = try await firstTextView(in: sheet)
        title.becomeFirstResponder()
        title.insertText("Dentist")
        try await pause(0.5)
        XCTAssertEqual(tabBarCount(), 1, "Starts with tabs.")

        try await switchToSideBySide(host)
        XCTAssertTrue(host.presentedViewController === sheet, "The same New Event sheet is still open.")
        XCTAssertEqual(textViews(in: sheet.view).first?.text, "Dentist", "What was typed is still there.")
    }

    func testAnOpenTaskEditorAndUnsentTaskTextSurviveAWidthChange() async throws {
        let (host, presentation, _) = try show(tasks: ["Essay"])
        presentation.newTaskText = "Half typed"
        presentation.editingTask = try XCTUnwrap(store?.tasks.first)
        let sheet = try await presented(by: host)

        try await switchToSideBySide(host)
        XCTAssertTrue(host.presentedViewController === sheet, "The same Edit Task sheet is still open.")
        let addField = try await wait("the Add a task field") { self.textFields(in: host.view).first }
        XCTAssertEqual(addField.text, "Half typed", "The task being typed is still in the field.")
    }

    /// Review L4. The editors' date pickers start the week where the grid does: their calendar carries the user's
    /// locale and first weekday. A bare Gregorian calendar has neither, so the pickers always started on Sunday.
    func testEditorDatePickersUseTheUsersWeek() async throws {
        let (host, presentation, navigator) = try show(tasks: ["Essay"])
        let user = Calendar.autoupdatingCurrent
        presentation.eventSheet = .new(navigator.selected)
        let eventSheet = try await presented(by: host)
        let eventPickers = try await wait("the event pickers") { self.datePickers(in: eventSheet.view).count == 2 ? self.datePickers(in: eventSheet.view) : nil }
        for picker in eventPickers {
            XCTAssertEqual(picker.calendar.identifier, .gregorian)
            XCTAssertEqual(picker.calendar.firstWeekday, user.firstWeekday)
            XCTAssertEqual(picker.calendar.locale?.identifier, user.locale?.identifier, "Was empty: no locale, so Sunday.")
        }

        presentation.eventSheet = nil
        _ = try await wait("the event sheet to close") { host.presentedViewController == nil ? true : nil }
        presentation.editingTask = try XCTUnwrap(store?.tasks.first)
        let taskSheet = try await presented(by: host)
        let assigned = try await wait("the Assigned picker") { self.datePickers(in: taskSheet.view).first }
        XCTAssertEqual(assigned.calendar.identifier, .gregorian)
        XCTAssertEqual(assigned.calendar.firstWeekday, user.firstWeekday)
        XCTAssertEqual(assigned.calendar.locale?.identifier, user.locale?.identifier)
    }

    // MARK: - Helpers

    private func show(tasks: [String] = []) throws -> (UIViewController, Presentation, CalendarNavigator) {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let folder = FileManager.default.temporaryDirectory.appending(path: "DaybookTests-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let store = DaybookStore(fileURL: folder.appending(path: "daybook.json"))
        for title in tasks { store.addTask(title: title) }
        self.store = store
        let navigator = CalendarNavigator(today: store.today)
        let presentation = Presentation()
        let host = UIHostingController(rootView: RootView()
            .environment(store)
            .environment(navigator)
            .environment(presentation))
        host.traitOverrides.horizontalSizeClass = .compact
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.makeKeyAndVisible()
        self.window = window
        addTeardownBlock { @MainActor in
            host.dismiss(animated: false)
            window.isHidden = true
        }
        return (host, presentation, navigator)
    }

    /// What a window resize or Split View does to the layout, then a moment for everything to settle.
    private func switchToSideBySide(_ host: UIViewController) async throws {
        host.traitOverrides.horizontalSizeClass = .regular
        _ = try await wait("the side-by-side layout") { tabBarCount() == 0 ? true : nil }
        try await pause(0.5)
    }

    private func presented(by host: UIViewController) async throws -> UIViewController {
        try await wait("a sheet") { host.presentedViewController }
    }

    private func firstTextView(in controller: UIViewController) async throws -> UITextView {
        try await wait("a text view") { self.textViews(in: controller.view).first }
    }

    private func textViews(in view: UIView) -> [UITextView] {
        (view as? UITextView).map { [$0] } ?? view.subviews.flatMap(textViews(in:))
    }

    private func datePickers(in view: UIView) -> [UIDatePicker] {
        (view as? UIDatePicker).map { [$0] } ?? view.subviews.flatMap(datePickers(in:))
    }

    private func textFields(in view: UIView) -> [UITextField] {
        (view as? UITextField).map { [$0] } ?? view.subviews.flatMap(textFields(in:))
    }

    private func tabBarCount() -> Int {
        func bars(_ view: UIView) -> [UITabBar] {
            ((view as? UITabBar).map { $0.isHidden ? [] : [$0] } ?? []) + view.subviews.flatMap(bars)
        }
        return window.map { bars($0).count } ?? 0
    }

    private func wait<T>(_ what: String, timeout: TimeInterval = 15, _ find: () -> T?) async throws -> T {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let found = find() { return found }
            try await pause(0.1)
        }
        return try XCTUnwrap(find(), "Never found \(what)")
    }

    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(for: .seconds(seconds))
    }
}
