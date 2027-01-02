import SwiftUI

/// Four small desktops, each with a window that shows what it would do, on the wallpaper that is there now.
struct BackdropPicker: View {
    @Binding var backdrop: Backdrop
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var wallpaper: CGImage?
    /// Nil until the wallpaper has been looked for, which takes a moment the first time.
    @State private var isFound: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Labelled("Window background", says)
            HStack(spacing: 12) {
                ForEach(Backdrop.allCases) { b in
                    Button(b.title) { backdrop = b }.buttonStyle(Tile(backdrop: b, wallpaper: wallpaper, isOn: b == backdrop))
                        .accessibilityLabel(b.title).hint(b.says).accessibilityAddTraits(b == backdrop ? .isSelected : [])
                }
            }
            .disabled(reduceTransparency).opacity(reduceTransparency ? 0.5 : 1)
        }
        .padding(.vertical, 2)
        .onAppear { if let screen = NSScreen.main { Wallpaper.find(for: screen) { image in withAnimation(.easeOut(duration: 0.2)) { wallpaper = image; isFound = image != nil } } } }
    }

    private var says: String {
        if reduceTransparency { return "Plain while Reduce Transparency is on in System Settings." }
        if backdrop == .wallpaper, isFound == false { return "macOS doesn’t let Pluck read this wallpaper without asking, so it looks like Tinted for now." }
        return backdrop.says
    }
}

/// Only the ring answers. The usual dimming thins every layer by itself, and the window behind shows through the one in front.
private struct Tile: ButtonStyle {
    var backdrop: Backdrop
    var wallpaper: CGImage?
    var isOn: Bool
    @State private var isOver = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous), ring = isOn ? 1 : configuration.isPressed ? 0.5 : isOver ? 0.25 : 0
        VStack(spacing: 5) {
            MiniDesk(backdrop: backdrop, wallpaper: wallpaper)
                .frame(height: 66)
                .clipShape(shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.18), lineWidth: 0.5))
                .overlay(shape.inset(by: -2.5).stroke(Color.accentColor, lineWidth: 2).opacity(ring))
            configuration.label.font(.system(size: 11, weight: isOn ? .semibold : .regular)).foregroundStyle(isOn ? .primary : Ink.detail)
        }
        .contentShape(Rectangle()).onHover { isOver = $0 }.hoverFade(isOver)
    }
}

private struct MiniDesk: View {
    var backdrop: Backdrop
    var wallpaper: CGImage?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, window = CGRect(x: w * 0.30, y: h * 0.26, width: w * 0.58, height: h * 0.60), shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
            ZStack(alignment: .topLeading) {
                desk(w, h)
                other(w, h)
                ground(w, h)
                    .mask(alignment: .topLeading) { shape.frame(width: window.width, height: window.height).offset(x: window.minX, y: window.minY) }
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1.5)
                shape.strokeBorder(.white.opacity(scheme == .dark ? 0.22 : 0.6), lineWidth: 0.5).frame(width: window.width, height: window.height).offset(x: window.minX, y: window.minY)
                HStack(spacing: 2) { ForEach([Color(red: 1, green: 0.37, blue: 0.34), Color(red: 1, green: 0.74, blue: 0.18), Color(red: 0.16, green: 0.79, blue: 0.25)], id: \.self) { Circle().fill($0).frame(width: 3, height: 3) } }
                    .offset(x: window.minX + 4.5, y: window.minY + 4.5)
            }
        }
    }

    @ViewBuilder private func desk(_ w: CGFloat, _ h: CGFloat) -> some View {
        if let wallpaper { Image(decorative: wallpaper, scale: 1).resizable().scaledToFill().frame(width: w, height: h).clipped() }
        else { Color(white: scheme == .dark ? 0.30 : 0.74) }
    }

    /// A window of another app.
    private func other(_ w: CGFloat, _ h: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 4).fill(Color(red: 1, green: 0.62, blue: 0.26)).frame(width: w * 0.46, height: h * 0.50).offset(x: w * 0.08, y: h * 0.14)
    }

    @ViewBuilder private func ground(_ w: CGFloat, _ h: CGFloat) -> some View {
        let isDark = scheme == .dark
        switch backdrop {
        case .wallpaper: desk(w, h).overlay(isDark ? Color(white: 0.115).opacity(0.80) : Color.white.opacity(0.77))
        case .seeThrough:
            // Measured on a real window with an orange one behind it: this much of the colour comes through, and its edge is lost.
            ZStack(alignment: .topLeading) {
                desk(w, h).blur(radius: 6, opaque: true)
                other(w, h).blur(radius: 4)
            }
            .overlay(isDark ? Color(red: 0.14, green: 0.133, blue: 0.145).opacity(0.76) : Color(white: 0.88).opacity(0.74))
        case .tinted:
            let mean = wallpaper.flatMap(Self.mean) ?? .gray
            Color(nsColor: .windowBackgroundColor).overlay(mean.opacity(0.16))
        case .plain: Color(nsColor: .windowBackgroundColor)
        }
    }

    private static func mean(_ image: CGImage) -> Color? {
        guard let c = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.interpolationQuality = .medium
        c.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let b = c.data!.assumingMemoryBound(to: UInt8.self)
        return Color(red: Double(b[0]) / 255, green: Double(b[1]) / 255, blue: Double(b[2]) / 255)
    }
}
