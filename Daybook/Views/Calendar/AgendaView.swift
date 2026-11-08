import SwiftUI

/// The selected day: a header and its events, or a quiet `No events`.
struct AgendaView<Top: View>: View {
    /// When true, the list also carries the month and grid above the agenda, in `top`.
    let scrollsWithGrid: Bool
    @ViewBuilder let top: Top
    let onEdit: (CalendarEvent) -> Void

    @Environment(DaybookStore.self) private var store
    @Environment(CalendarNavigator.self) private var navigator
    @Environment(\.screenMargin) private var margin

    var body: some View {
        let day = navigator.selected
        let events = store.events(on: day)
        GeometryReader { proxy in
            List {
                top
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)

                Text(Wording.agendaHeader(day: day, today: navigator.today))
                    .font(.headline)
                    .padding(.top, 14)
                    .padding(.bottom, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .listRowInsets(EdgeInsets(top: 0, leading: margin, bottom: 0, trailing: margin))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("agendaHeader")

                if events.isEmpty {
                    Text("No events")
                        .foregroundStyle(Palette.label2)
                        .frame(maxWidth: .infinity, minHeight: scrollsWithGrid ? 120 : max(56, proxy.size.height - 110))
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .accessibilityIdentifier("noEvents")
                } else {
                    ForEach(events) { event in
                        AgendaRow(event: event, day: day, uses24Hour: store.uses24Hour) {
                            onEdit(event)
                        }
                        .listRowInsets(EdgeInsets(top: 0, leading: margin, bottom: 0, trailing: margin))
                        .listRowBackground(Color.clear)
                        .hairlineSeparators()
                        .listRowSeparator(event.id == events.last?.id ? .hidden : .automatic, edges: .bottom)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                withMotion { store.deleteEvent(id: event.id) }
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .tint(Palette.accentFill)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .environment(\.defaultMinListRowHeight, 1)
            // A new day starts from the top, with its header in view. Not when the grid is in the list too:
            // whoever just picked a day is looking at the grid.
            .id(scrollsWithGrid ? nil : day)
        }
    }
}

/// A 3 pt accent bar on the leading edge, the title, and the time line. Tapping anywhere edits.
struct AgendaRow: View {
    let event: CalendarEvent
    let day: CalendarDay
    let uses24Hour: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(Palette.accentText)
                    .frame(width: 3)
                    .padding(.vertical, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.title)
                        .font(.body)
                        .foregroundStyle(.primary)
                    Text(event.timeLine(on: day, uses24Hour: uses24Hour))
                        .font(.subheadline)
                        .foregroundStyle(Palette.label2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 9)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("agendaRow")
    }
}
