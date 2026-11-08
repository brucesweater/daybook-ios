import SwiftUI

@main
struct DaybookApp: App {
    @State private var store: DaybookStore
    @State private var navigator: CalendarNavigator
    @State private var presentation = Presentation(completedIsExpanded: LaunchOptions.current.expandCompleted)

    init() {
        let store = LaunchOptions.current.makeStore()
        _store = State(initialValue: store)
        _navigator = State(initialValue: CalendarNavigator(today: store.today))
    }

    /// One window. The app has one store and one navigator, and its layouts are made for a single window, so the
    /// Info.plist turns multiple scenes off (`UIApplicationSupportsMultipleScenes`).
    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(navigator)
                .environment(presentation)
                .tint(Palette.accentText)
        }
    }
}
