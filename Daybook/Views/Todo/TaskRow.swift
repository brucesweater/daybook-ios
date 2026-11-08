import SwiftUI

/// One task: the check circle, the title, one line of notes if there are any, and the age line.
struct TaskRow: View {
    let task: TodoTask
    let circleSize: CGFloat
    /// Drawn under Completed. The done look (grey title, `Done … · took …`) comes from where the row is drawn, not
    /// from the task's state: when a check-off settles, the open row animates away in the same transaction that
    /// completes it, and it must leave looking the way it did rather than swap its text mid-fade.
    let isInCompleted: Bool
    let onEdit: () -> Void

    @Environment(DaybookStore.self) private var store
    /// Centres the circle on the title's first line at every text size.
    @ScaledMetric(relativeTo: .body) private var firstLineCentre: CGFloat = 6

    private var isChecked: Bool { task.isCompleted }

    var body: some View {
        let circleLift = firstLineCentre
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            CheckButton(title: task.title, isChecked: isChecked, circleSize: circleSize) {
                withMotion { store.toggleDone(id: task.id) }
            }
            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + circleLift }

            Button(action: onEdit) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title)
                        .font(.body)
                        .strikethrough(isChecked)
                        .foregroundStyle(isInCompleted ? Palette.label2 : Color.primary)
                        .fixedSize(horizontal: false, vertical: true)

                    if !task.notes.isBlank {
                        Text(task.notes)
                            .font(.footnote)
                            .foregroundStyle(Palette.label2)
                            .lineLimit(1)
                    }

                    if isInCompleted, let completedAt = task.completedAt {
                        Text(Wording.doneLine(completedAt: completedAt, assignedAt: task.assignedAt, currentYear: store.today.year))
                            .font(.subheadline)
                            .foregroundStyle(Palette.label2)
                            .accessibilityIdentifier("doneLine")
                    } else {
                        AgeLine(assignedAt: task.assignedAt)
                    }
                }
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edits this task")
        }
    }
}

/// `Assigned 3 days ago`. On its own so only this line redraws when the clock ticks.
private struct AgeLine: View {
    let assignedAt: Date

    @Environment(DaybookStore.self) private var store

    var body: some View {
        let elapsed = store.now.timeIntervalSince(assignedAt)
        let tier = AgeTier(elapsed: elapsed)
        Text(Wording.age(elapsed: elapsed))
            .font(.subheadline.weight(tier == .fresh ? .regular : .medium))
            .foregroundStyle(color(for: tier))
            .accessibilityIdentifier("ageLine")
    }

    private func color(for tier: AgeTier) -> Color {
        switch tier {
        case .fresh: Palette.label2
        case .warm: Palette.ageWarm
        case .old: Palette.ageOld
        }
    }
}

/// The 22 pt circle in its 44 pt tap target.
private struct CheckButton: View {
    let title: String
    let isChecked: Bool
    let circleSize: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            CheckCircle(isChecked: isChecked, size: circleSize)
                .frame(width: Layout.checkTarget, height: Layout.checkTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isChecked ? "Mark \(title) as not done" : "Mark \(title) as done")
        .accessibilityAddTraits(isChecked ? .isSelected : [])
    }
}

/// Empty: a thin grey ring. Checked: it fills with the accent colour and a white check draws in.
struct CheckCircle: View {
    let isChecked: Bool
    var size: CGFloat = Layout.checkCircle

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The stroke keeps its proportion to the circle.
    private var ringWidth: CGFloat { size / Layout.checkCircle * 1.5 }
    private var checkWidth: CGFloat { size / Layout.checkCircle * 2 }

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(Palette.label3, lineWidth: ringWidth)
                .opacity(isChecked ? 0 : 1)
            Circle()
                .fill(Palette.accentFill)
                .scaleEffect(isChecked || reduceMotion ? 1 : 0.5)
                .opacity(isChecked ? 1 : 0)
                .animation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.25), value: isChecked)
            CheckmarkShape()
                .trim(from: 0, to: isChecked ? 1 : 0)
                .stroke(.white, style: StrokeStyle(lineWidth: checkWidth, lineCap: .round, lineJoin: .round))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.24).delay(isChecked ? 0.06 : 0), value: isChecked)
        }
        .frame(width: size, height: size)
    }
}

private struct CheckmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.width * 0.28, y: rect.height * 0.52))
        path.addLine(to: CGPoint(x: rect.width * 0.44, y: rect.height * 0.68))
        path.addLine(to: CGPoint(x: rect.width * 0.73, y: rect.height * 0.36))
        return path
    }
}
