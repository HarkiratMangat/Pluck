import SwiftUI

/// The see-through sheet under Settings, History and the notification: what lies behind is blurred and then tinted, deep in dark
/// mode, lighter in light mode, where a deep tint would be plain white. Behind a window that is always the wallpaper, whatever
/// other window lies in between. Behind the notification it is whatever is there.
struct Glass: View {
    /// Soaks in a little, in light mode only.
    var ink: Color
    var from: UnitPoint = .leading
    var reach: CGFloat = 170
    var radius: CGFloat = 0
    var isSolid = false
    var isWindow = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme

    static let dark = Color(red: 0.122, green: 0.122, blue: 0.129).opacity(0.66), light = Color.white.opacity(0.36)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            if isSolid || reduceTransparency { shape.fill(Color(nsColor: .windowBackgroundColor)) } else {
                #if DEBUG
                if isWindow, !WallpaperGround.Pane.isSeeThrough { WallpaperGround() } else { Frost(radius: radius) }
                #else
                if isWindow { WallpaperGround() } else { Frost(radius: radius) }
                #endif
                #if DEBUG
                if !(isWindow && WallpaperGround.Pane.isFlat) { shape.fill(scheme == .dark ? Self.dark : Self.light) }
                #else
                shape.fill(scheme == .dark ? Self.dark : Self.light)
                #endif
            }
            if scheme != .dark { shape.fill(RadialGradient(colors: [ink.opacity(0.18), ink.opacity(0)], center: from, startRadius: 0, endRadius: reach)) }
        }
    }
}

/// The blur of what lies behind the window, which macOS draws.
private struct Frost: NSViewRepresentable {
    var radius: CGFloat
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        (v.material, v.blendingMode, v.state) = (.popover, .behindWindow, .active)
        guard radius > 0 else { return v }  // A window rounds its own corners.
        let side = radius * 2 + 1
        let mask = NSImage(size: NSSize(width: side, height: side), flipped: false) { r in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            c.addPath(Path(roundedRect: r, cornerRadius: radius, style: .continuous).cgPath)
            c.fillPath()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        mask.resizingMode = .stretch
        v.maskImage = mask
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}
