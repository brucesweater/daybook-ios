import SwiftUI
import UniformTypeIdentifiers

/// The to-do list. Oldest open task on top, each one always showing how long it has been waiting.
struct TodoScreen: View {
    let toastScope: ToastScope
    /// For the iPad layout. The system's large title gets no margin in a pane that doesn't start at the window's
    /// edge, so there it would hug the divider. This pane draws its own instead, level with the month next door.
    var drawsOwnTitle = false

    @Environment(DaybookStore.self) private var store
    @Environment(\.screenMargin) private var margin
    @ScaledMetric(relativeTo: .body) private var scaledCircle: CGFloat = Layout.checkCircle
    /// The task editor, the backup flow and Completed's open state live above the layouts. See `Presentation`.
    @Environment(Presentation.self) private var presentation
    /// iPad: the pane's own title has scrolled away, so the bar shows a small one, as an iPhone's collapsed title does.
    @State private var ownTitleIsOffscreen = false
    /// The pending scroll to a task just added. A newer task replaces it.
    @State private var reveal: Task<Void, Never>?

    private static let completedHeaderID = "completedHeader"

    var body: some View {
        let open = store.openTasks
        let completed = store.completedTasks

        ScrollViewReader { scroller in
            List {
                if drawsOwnTitle {
                    Text("To-Do")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .listRowInsets(EdgeInsets(top: 4, leading: margin, bottom: 2, trailing: margin))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("todoTitle")
                        .onAppear { ownTitleIsOffscreen = false }
                        .onDisappear { ownTitleIsOffscreen = true }
                }

                if let summary = Wording.taskSummary(open: store.openCount, total: store.tasks.count) {
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(Palette.label2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .listRowInsets(EdgeInsets(top: 0, leading: margin, bottom: 6, trailing: margin))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .accessibilityIdentifier("taskSummary")
                }

                ForEach(open) { task in
                    row(task, isLast: completed.isEmpty && task.id == open.last?.id, isInCompleted: false)
                }

                if !completed.isEmpty {
                    CompletedHeader(count: completed.count, isExpanded: presentation.completedIsExpanded) {
                        withMotion {
                            presentation.completedIsExpanded.toggle()
                            // What was just asked for shouldn't open out of sight below the fold.
                            if presentation.completedIsExpanded { scroller.scrollTo(Self.completedHeaderID, anchor: .top) }
                        }
                    }
                    .id(Self.completedHeaderID)
                    if presentation.completedIsExpanded {
                        ForEach(completed) { task in
                            row(task, isLast: task.id == completed.last?.id, isInCompleted: true)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .environment(\.defaultMinListRowHeight, 1)
            .onChange(of: store.lastAddedTaskID) { _, id in
                guard let id else { return }
                // Bring the new task into view once it has animated in. Scrolled to any sooner, the list works from
                // a guess at where the row will be, and the task just typed stays under the bar and the keyboard.
                reveal?.cancel()
                reveal = Task {
                    try? await Task.sleep(for: .milliseconds(400))
                    guard !Task.isCancelled else { return }
                    withMotion { scroller.scrollTo(id, anchor: .bottom) }
                }
            }
            #if DEBUG
            .onAppear {
                if LaunchOptions.current.expandCompleted { scroller.scrollTo(Self.completedHeaderID, anchor: .top) }
            }
            #endif
        }
        .overlay {
            if store.tasks.isEmpty {
                // Huge text in a short window loses the picture first. With the keyboard up as well there's no room
                // for any of it, and whoever is typing doesn't need telling.
                ViewThatFits(in: .vertical) {
                    emptyState { Label("Nothing to do", systemImage: "checklist") }
                    emptyState { Text("Nothing to do").fontWeight(.bold) }
                    Color.clear
                }
            }
        }
        .overlay(alignment: .bottom) { UndoToastHost(scope: toastScope) }
        .pinnedBottomBar { AddTaskBar() }
        .background(Palette.background)
        .navigationTitle(drawsOwnTitle && !ownTitleIsOffscreen ? "" : "To-Do")
        .navigationBarTitleDisplayMode(drawsOwnTitle ? .inline : .large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { BackupMenu(flow: presentation.backup) }
        }
        // The task sheet and the backup pickers and alerts hang on RootView, above the layouts.
        .sensoryFeedback(.success, trigger: store.checkOffCount)
    }

    private func emptyState(@ViewBuilder title: () -> some View) -> some View {
        ContentUnavailableView {
            title()
        } description: {
            Text("Add a task below.")
                .foregroundStyle(Palette.label2)
        }
        .accessibilityIdentifier("todoEmpty")
    }

    private func row(_ task: TodoTask, isLast: Bool, isInCompleted: Bool) -> some View {
        let circleSize = min(scaledCircle, Layout.checkCircleLimit)
        return TaskRow(task: task, circleSize: circleSize, isInCompleted: isInCompleted) { presentation.editingTask = task }
            .id(task.id)
            // The circle's edge lines up with the title and the count above, at every text size.
            .listRowInsets(EdgeInsets(top: 0, leading: margin - (Layout.checkTarget - circleSize) / 2, bottom: 0, trailing: margin))
            .listRowBackground(Color.clear)
            .hairlineSeparators()
            .listRowSeparator(isLast ? .hidden : .automatic, edges: .bottom)
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button(role: .destructive) {
                    withMotion { store.deleteTask(id: task.id) }
                } label: {
                    Label("Delete", systemImage: "trash")
                }
                .tint(Palette.accentFill)
            }
    }
}

/// `Completed (12)` with a chevron, and a quiet `Clear`.
private struct CompletedHeader: View {
    let count: Int
    let isExpanded: Bool
    let onToggle: () -> Void

    @Environment(DaybookStore.self) private var store
    @Environment(\.screenMargin) private var margin
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Side by side until the text gets so big that `Completed` would have to break in half to share a line.
    private var layout: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 12))
    }

    var body: some View {
        layout {
            Button(action: onToggle) {
                HStack(spacing: 6) {
                    Text(verbatim: "Completed (\(count))")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Palette.label2)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            .accessibilityIdentifier("completedHeader")

            Button {
                withMotion { store.clearCompleted() }
            } label: {
                Text("Clear")
                    .font(.subheadline)
                    .foregroundStyle(Palette.label2)
                    // A full 44 pt target. The extra width grows leftwards, so the word stays on the margin.
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Clear Completed Tasks")
            .accessibilityIdentifier("clearCompleted")
        }
        .padding(.top, 6)
        .listRowInsets(EdgeInsets(top: 0, leading: margin, bottom: 0, trailing: margin))
        .listRowBackground(Color.clear)
        .hairlineSeparators()
        .listRowSeparator(isExpanded ? .automatic : .hidden, edges: .bottom)
    }
}
