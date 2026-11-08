import SwiftUI
import UIKit

/// Which toasts a screen shows. On iPhone only one screen is visible, so it shows them all. On iPad each of
/// the two screens shows its own, near the list that changed.
enum ToastScope {
    case all, events, tasks

    func includes(_ kind: UndoToast.Kind) -> Bool {
        switch self {
        case .all: true
        case .events: kind.isAboutEvents
        case .tasks: !kind.isAboutEvents
        }
    }
}

/// The undo capsule. Place it as a bottom overlay of a screen.
struct UndoToastHost: View {
    let scope: ToastScope
    @Environment(DaybookStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.screenMargin) private var margin

    private var visibleToast: UndoToast? {
        store.toast.flatMap { scope.includes($0.kind) ? $0 : nil }
    }

    var body: some View {
        ZStack {
            if let toast = visibleToast {
                UndoToastView(toast: toast)
                    .id(toast.id)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.28), value: visibleToast?.id)
        .padding(.horizontal, margin)
        .padding(.bottom, 12)
        .onChange(of: visibleToast?.id) { _, id in
            if id != nil, let message = visibleToast?.kind.message {
                UIAccessibility.post(notification: .announcement, argument: message)
            }
        }
    }
}

private struct UndoToastView: View {
    let toast: UndoToast
    @Environment(DaybookStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize

    /// One line, until the text is so big that the words would have to break in half to share it with `Undo`.
    private var layout: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 14 - undoInset))
    }

    /// On one line, `Undo` takes `undoInset` of the capsule's spacing and trailing padding into its own frame, so
    /// it reaches a 44 pt target without moving a pixel of what's drawn.
    private let undoInset: CGFloat = 4

    var body: some View {
        let oneLine = !typeSize.isAccessibilitySize
        layout {
            Text(toast.kind.message)
                .font(.subheadline)
                .accessibilityIdentifier("toastMessage")
            Button {
                withMotion { store.undoLastDelete() }
            } label: {
                Text("Undo")
                    .padding(.horizontal, oneLine ? undoInset : 0)
                    .frame(minWidth: oneLine ? 44 : nil, minHeight: 44)
                    .contentShape(.rect)
            }
            .font(.subheadline.bold())
            .foregroundStyle(Palette.accentText)
            .accessibilityIdentifier("toastUndo")
        }
        .padding(.leading, 20)
        .padding(.trailing, oneLine ? 16 - undoInset : 16)
        .frame(minHeight: 46)
        // A capsule at one line's height, and a rounded card when very large text needs more.
        .floatingSurface(in: .rect(cornerRadius: 24, style: .continuous))
    }
}
