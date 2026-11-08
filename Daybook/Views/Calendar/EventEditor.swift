import SwiftUI

/// New Event and Edit Event.
struct EventEditor: View {
    let sheet: EventSheet
    let onSaved: (CalendarEvent) -> Void

    @Environment(DaybookStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft: EventDraft
    @State private var original: EventDraft
    @FocusState private var titleIsFocused: Bool

    init(sheet: EventSheet, draft: EventDraft, onSaved: @escaping (CalendarEvent) -> Void) {
        self.sheet = sheet
        self.onSaved = onSaved
        _draft = State(initialValue: draft)
        _original = State(initialValue: draft)
    }

    private var isNew: Bool {
        if case .new = sheet { return true }
        return false
    }

    private var pickerParts: DatePicker.Components {
        draft.allDay ? [.date] : [.date, .hourAndMinute]
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TitleField(text: $draft.title, focus: $titleIsFocused, identifier: "eventTitleField")
                }

                Section {
                    Toggle("All-day", isOn: Binding(get: { draft.allDay }, set: { on in
                        withMotion { draft.setAllDay(on) }
                    }))
                    .accessibilityIdentifier("allDaySwitch")

                    DatePicker("Starts", selection: startBinding, in: earliestStart...latestMoment, displayedComponents: pickerParts)
                        .fitsDatePills()
                        .accessibilityIdentifier("startsPicker")

                    DatePicker("Ends", selection: endBinding, in: earliestEnd...latestMoment, displayedComponents: pickerParts)
                        .fitsDatePills()
                        .accessibilityIdentifier("endsPicker")
                }
                // The pickers edit wall-clock values, in UTC so that every day has 24 hours. See `WallClock`.
                .environment(\.timeZone, .gmt)
                .environment(\.calendar, WallClock.pickerCalendar(week: .autoupdatingCurrent))

                Section {
                    NotesField(text: $draft.notes, identifier: "eventNotesField")
                }

                if case .edit(let event) = sheet {
                    Section {
                        Button(role: .destructive) {
                            store.deleteEvent(id: event.id)
                            dismiss()
                        } label: {
                            Text("Delete Event")
                                .foregroundStyle(Palette.accentText)
                                .frame(maxWidth: .infinity)
                        }
                        .accessibilityIdentifier("deleteEvent")
                    }
                }
            }
            .navigationTitle(isNew ? "New Event" : "Edit Event")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("cancelEditor")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isNew ? "Add" : "Save", action: save)
                        .disabled(!draft.canSave)
                        .accessibilityIdentifier("saveEditor")
                }
            }
        }
        .interactiveDismissDisabled(draft != original)
        .onAppear {
            if isNew { titleIsFocused = true }
        }
    }

    private var startBinding: Binding<Date> {
        Binding(get: {
            WallClock.date(day: draft.startDay, minutes: draft.startMinutes)
        }, set: { date in
            let parts = WallClock.parts(of: date)
            draft.setStart(day: parts.day, minutes: draft.allDay ? draft.startMinutes : parts.minutes)
        })
    }

    private var endBinding: Binding<Date> {
        Binding(get: {
            WallClock.date(day: draft.endDay, minutes: draft.endMinutes)
        }, set: { date in
            let parts = WallClock.parts(of: date)
            draft.setEnd(day: parts.day, minutes: draft.allDay ? draft.endMinutes : parts.minutes)
        })
    }

    /// Moving Ends before Starts is not allowed. All-day compares whole days.
    private var earliestEnd: Date {
        WallClock.date(day: draft.startDay, minutes: draft.allDay ? 0 : draft.startMinutes)
    }

    /// The pickers keep to `draft.bounds`, the days the app can show, so an edit can't make a date it can't show
    /// or a year the file format can't write. The draft clamps as well; this keeps the picker from offering them.
    private var earliestStart: Date {
        WallClock.date(day: draft.bounds.lowerBound, minutes: 0)
    }

    private var latestMoment: Date {
        WallClock.date(day: draft.bounds.upperBound, minutes: 1_439)
    }

    private func save() {
        guard draft.canSave else { return }
        let id: String
        switch sheet {
        case .new: id = store.newEventID()
        case .edit(let event): id = event.id
        }
        let event = draft.makeEvent(id: id)
        store.saveEvent(event)
        onSaved(event)
        dismiss()
    }
}
