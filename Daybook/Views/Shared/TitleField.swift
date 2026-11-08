import SwiftUI

/// A title field for the editors. Long titles wrap instead of scrolling out of sight, but a title is still
/// one line of text: Return puts the keyboard away rather than starting a new line.
struct TitleField: View {
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    let identifier: String

    var body: some View {
        TextField("Title", text: $text, prompt: Text("Title").foregroundStyle(Palette.label3), axis: .vertical)
            .focused(focus)
            .submitLabel(.return)
            .onChange(of: text) { _, new in
                guard new.contains(where: \.isNewline) else { return }
                text = new.filter { !$0.isNewline }
                focus.wrappedValue = false
            }
            .accessibilityIdentifier(identifier)
    }
}

/// A notes field for the editors: room for a few lines, growing with what's typed.
struct NotesField: View {
    @Binding var text: String
    let identifier: String

    var body: some View {
        TextField("Notes", text: $text, prompt: Text("Notes").foregroundStyle(Palette.label3), axis: .vertical)
            .lineLimit(3...12)
            .accessibilityIdentifier(identifier)
    }
}
