import Observation
import SwiftUI

/// What is open on screen: the editor sheets, the backup flow, the Completed section and a task still being typed.
///
/// Like `CalendarNavigator`, it lives above the layouts, and `RootView` attaches the sheets and alerts above them too.
/// An iPad window that changes between one screen and two rebuilds both screens, so anything kept in them would be
/// lost, an open editor and what was typed into it included.
@Observable @MainActor
final class Presentation {
    var eventSheet: EventSheet?
    var editingTask: TodoTask?
    var completedIsExpanded: Bool
    /// What's in `Add a task` and hasn't been added yet.
    var newTaskText = ""
    let backup = BackupFlow()

    init(completedIsExpanded: Bool = false) {
        self.completedIsExpanded = completedIsExpanded
    }
}
