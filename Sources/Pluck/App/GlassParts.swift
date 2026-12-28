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

enum GlassParts {
    static var isHere: Bool { if #available(macOS 26, *) { true } else { false } }
}
