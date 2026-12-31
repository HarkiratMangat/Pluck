import SwiftUI

// The buttons and toolbars are macOS's own glass from macOS 26 on. Older ones have none, and keep what stood there before.

extension View {
    /// Every button inside, unless it has a style of its own.
    @ViewBuilder func glassButtons() -> some View {
        if #available(macOS 26, *) { buttonStyle(.glass) } else { self }
    }
    /// The one that Return presses, in the accent colour.
    @ViewBuilder func glassMain() -> some View {
        if #available(macOS 26, *) { buttonStyle(.glassProminent) } else { buttonStyle(.borderedProminent) }
    }
    /// A ground of glass in this shape. It answers to the pointer by itself. `before` is what macOS 14 and 15 show.
    @ViewBuilder func glassGround(_ shape: some InsettableShape, tint: Color? = nil, isEnabled: Bool = true, before: some View) -> some View {
        if #available(macOS 26, *) { glassEffect(.regular.tint(tint).interactive(isEnabled), in: shape) } else { background(before) }
    }
}

extension View {
    /// How a button of Pluck's own lights up under the pointer: at once, but softly, and it goes a little slower than it comes.
    /// Pressing it, rows of a list and the menu have no fade, as in macOS.
    func hoverFade(_ isOver: Bool) -> some View { modifier(HoverFade(isOver: isOver)) }
}
private struct HoverFade: ViewModifier {
    var isOver: Bool
    @Environment(\.accessibilityReduceMotion) private var isCalm
    func body(content: Content) -> some View { content.animation(isCalm ? nil : .easeOut(duration: (isOver ? 0.10 : 0.20) * SettingsPlace.pace), value: isOver) }
}

enum GlassParts {
    static var isHere: Bool { if #available(macOS 26, *) { true } else { false } }
}
