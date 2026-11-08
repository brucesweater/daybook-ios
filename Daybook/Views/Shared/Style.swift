import SwiftUI
import UIKit

/// The design tokens from SPEC.md. `.primary` stands in for `label`, which matches closely. Everything else
/// comes from the asset catalog, because the system's secondary greys are lighter than these and these were
/// chosen to pass WCAG AA.
enum Palette {
    static let accentFill = Color("AccentFill")
    static let accentText = Color("AccentColor")
    static let label2 = Color("Label2")
    static let label3 = Color("Label3")
    static let hairline = Color("Hairline")
    static let ageWarm = Color("AgeWarm")
    static let ageOld = Color("AgeOld")
    /// The inverted text on the selected-day disc, and the page behind everything.
    static let background = Color(uiColor: .systemBackground)
}

enum Layout {
    /// The leading and trailing margin of screen content, the same one the system gives a large title: 16 pt
    /// on smaller phones, 20 pt on larger phones and iPad.
    static func margin(windowWidth: CGFloat, isRegularWidth: Bool) -> CGFloat {
        isRegularWidth || windowWidth >= 414 ? 20 : 16
    }

    /// The check circle, and the tap target around it. The circle grows with very large text, so it still reads
    /// as belonging to the row, but only so far: the words are what need the room.
    static let checkCircle: CGFloat = 22
    static let checkCircleLimit: CGFloat = 30
    static let checkTarget: CGFloat = 44
}

extension EnvironmentValues {
    /// See `Layout.margin`. Set once, at the root.
    @Entry var screenMargin: CGFloat = 16
}

/// Runs a change with an animation, or without one when Reduce Motion is on.
@MainActor
func withMotion(_ animation: Animation = .smooth(duration: 0.28), _ change: () -> Void) {
    if UIAccessibility.isReduceMotionEnabled {
        change()
    } else {
        withAnimation(animation, change)
    }
}

extension View {
    /// A floating surface: Liquid Glass on iOS 26, a material with a barely-there shadow before that. The glass
    /// carries a tint of the page colour, so words stay legible with busy content passing underneath.
    @ViewBuilder
    func floatingSurface(in shape: some Shape) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.tint(Palette.background.opacity(0.72)), in: shape)
        } else {
            modifier(MaterialSurface(shape: shape))
        }
    }

    /// Pins a bar above the bottom edge, following the keyboard. On iOS 26 content also softens as it passes
    /// under the bar, the way it does under the system's own bars, so it can't muddy what's in the bar.
    @ViewBuilder
    func pinnedBottomBar(@ViewBuilder _ bar: () -> some View) -> some View {
        if #available(iOS 26, *) {
            safeAreaBar(edge: .bottom, spacing: 0, content: bar)
        } else {
            safeAreaInset(edge: .bottom, spacing: 0, content: bar)
        }
    }

    /// The system's date and time pills can't shrink or wrap, so at the very largest text size a long date would
    /// run out of its row on a small phone. One step down, it fits.
    func fitsDatePills() -> some View {
        dynamicTypeSize(...DynamicTypeSize.accessibility4)
    }

    /// A hairline in the design's colour instead of the system's heavier separator, ending where the row's content
    /// ends. Left alone, its right end depends on where the list sits in the window.
    func hairlineSeparators() -> some View {
        listRowSeparatorTint(Palette.hairline)
            .alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] }
    }
}

private struct MaterialSurface<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .background(.regularMaterial, in: shape)
            .shadow(color: .black.opacity(colorScheme == .light ? 0.08 : 0), radius: 12, y: 3)
    }
}

/// A thin horizontal rule, one device pixel tall.
struct Hairline: View {
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(height: 1 / displayScale)
            .accessibilityHidden(true)
    }
}

extension String {
    var isBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}
