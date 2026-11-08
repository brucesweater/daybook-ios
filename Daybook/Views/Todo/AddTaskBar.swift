import SwiftUI

/// The pinned `Add a task` field. Return adds and keeps the keyboard up, so several can be typed in a row.
/// Return on a blank field adds nothing and puts the keyboard away.
struct AddTaskBar: View {
    @Environment(DaybookStore.self) private var store
    @Environment(\.screenMargin) private var margin
    /// Holds the text not added yet, so it survives an iPad window changing layout. See `Presentation`.
    @Environment(Presentation.self) private var presentation
    @FocusState private var isFocused: Bool

    var body: some View {
        @Bindable var presentation = presentation
        HStack(spacing: 10) {
            Image(systemName: "plus")
                .font(.body.weight(.medium))
                // One quiet colour. Label-3 is kept for the placeholder and the empty check circle.
                .foregroundStyle(Palette.label2)
                .accessibilityHidden(true)

            TextField("Add a task", text: $presentation.newTaskText, prompt: Text("Add a task").foregroundStyle(Palette.label3))
                .focused($isFocused)
                .submitLabel(.return)
                .onSubmit(add)
                .accessibilityIdentifier("addTaskField")
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .contentShape(.capsule)
        .onTapGesture { isFocused = true }
        .floatingSurface(in: .capsule)
        .padding(.horizontal, margin)
        .padding(.vertical, 8)
        #if DEBUG
        .onAppear {
            if LaunchOptions.current.focusAddTask { isFocused = true }
        }
        #endif
    }

    private func add() {
        guard !presentation.newTaskText.isBlank else {
            presentation.newTaskText = ""
            isFocused = false
            return
        }
        withMotion { store.addTask(title: presentation.newTaskText) }
        presentation.newTaskText = ""
        isFocused = true
    }
}
