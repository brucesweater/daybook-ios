import SwiftUI

/// Edit Task: Title, Notes, Assigned, and Delete Task in red.
struct TaskEditor: View {
    let task: TodoTask

    @Environment(DaybookStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var notes: String
    @State private var assignedAt: Date
    /// Can't be in the future. Fixed when the sheet opens. A task imported from a device whose clock ran fast may
    /// already be there, and opening it must not quietly change its date.
    @State private var latestAssignable: Date
    @FocusState private var titleIsFocused: Bool

    init(task: TodoTask) {
        self.task = task
        _title = State(initialValue: task.title)
        _notes = State(initialValue: task.notes)
        _assignedAt = State(initialValue: task.assignedAt)
        _latestAssignable = State(initialValue: max(Date(), task.assignedAt))
    }

    private var hasChanges: Bool {
        title != task.title || notes != task.notes || assignedAt != task.assignedAt
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TitleField(text: $title, focus: $titleIsFocused, identifier: "taskTitleField")
                    NotesField(text: $notes, identifier: "taskNotesField")
                }

                Section {
                    // Never earlier than the file format can write, or the next launch couldn't read the store.
                    DatePicker("Assigned", selection: $assignedAt, in: Timestamp.earliest...latestAssignable)
                        .fitsDatePills()
                        .environment(\.calendar, CalendarDay.pickerCalendar(.autoupdatingCurrent, week: .autoupdatingCurrent))
                        .accessibilityIdentifier("assignedPicker")
                }

                Section {
                    Button(role: .destructive) {
                        store.deleteTask(id: task.id)
                        dismiss()
                    } label: {
                        Text("Delete Task")
                            .foregroundStyle(Palette.accentText)
                            .frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("deleteTask")
                }
            }
            .navigationTitle("Edit Task")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("cancelEditor")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.updateTask(id: task.id, title: title, notes: notes, assignedAt: assignedAt)
                        dismiss()
                    }
                    .disabled(title.isBlank)
                    .accessibilityIdentifier("saveEditor")
                }
            }
        }
        .interactiveDismissDisabled(hasChanges)
    }
}
