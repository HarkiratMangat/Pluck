import AppKit

/// The menu bar icon says what a capture brought, with the notification's own icon in the same ink. The marks catch the slip, it
/// turns over like a card, and a moment later everything goes back. Nothing runs while it only stands there.
@MainActor
final class MenuMark {
    private weak var button: NSStatusBarButton?
    private var timer: Timer?
    private var began: CFTimeInterval = 0
    private var stay = 0.0
    private var icon = Icon.text, ink = Ink.cyan
    /// What was still there when the next thing happened. The slip then only turns once more.
    private var before: (icon: Icon, ink: NSColor)?
    init(_ button: NSStatusBarButton?) { self.button = button }

    /// `near`: how far the marks have closed in. `level`: the slip lies straight between them. `tint`: how much ink there is.
    /// `room`: the marks have moved out for the icon. `slip` and `sign`: how wide the two sides of the card are seen.
    struct Pose: Equatable { var near: CGFloat = 0, level: CGFloat = 0, tint: CGFloat = 0, room: CGFloat = 0, slip: CGFloat = 1, sign: CGFloat = 0 }

    static let there = 0.28, back = 0.3
    private static let settled = Pose(level: 1, tint: 1, room: 1, slip: 0, sign: 1)

    func say(_ icon: Icon, _ ink: NSColor, isProblem: Bool = false) {
        #if DEBUG
        if ProcessInfo.processInfo.environment["PLUCK_QUIET"] != nil { print("icon: \(icon.rawValue), \(isProblem ? 3 : 1.6) s") }
        #endif
        before = timer == nil ? nil : (self.icon, self.ink)
        (self.icon, self.ink, stay, began) = (icon, ink, isProblem ? 3 : 1.6, CACurrentMediaTime())
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            button?.image = Ink.menuIcon(Self.settled, icon, ink)
            schedule(stay, repeats: false) { $0.rest() }
        } else { move() }
    }

    private func schedule(_ seconds: TimeInterval, repeats: Bool, _ work: @escaping @MainActor (MenuMark) -> Void) {
        timer?.invalidate()
        let t = Timer(timeInterval: seconds, repeats: repeats) { [weak self] t in MainActor.assumeIsolated { if let self { work(self) } else { t.invalidate() } } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// How everything stands at a moment. Nil once it is over.
    static func pose(at t: Double, stay: Double = 1.6) -> Pose? {
        func ease(_ a: Double, _ b: Double, _ t: Double) -> CGFloat { let k = min(1, max(0, (t - a) / (b - a))); return CGFloat(k * k * (3 - 2 * k)) }
        func out(_ a: Double, _ b: Double, _ t: Double) -> CGFloat { let k = min(1, max(0, (t - a) / (b - a))); return CGFloat(1 - pow(1 - k, 3)) }
        if t <= stay { return Pose(near: ease(0, 0.09, t) - ease(0.09, 0.24, t), level: ease(0, 0.1, t), tint: ease(0.05, 0.13, t), room: ease(0.09, 0.24, t), slip: 1 - ease(0.09, 0.16, t), sign: out(0.16, there, t)) }
        let e = t - stay
        guard e < back else { return nil }
        return Pose(level: 1 - ease(0.12, back, e), tint: 1 - ease(0.1, 0.24, e), room: 1 - ease(0.04, 0.2, e), slip: ease(0.08, 0.17, e), sign: 1 - ease(0, 0.08, e))
    }

    private func move() { schedule(1 / 60, repeats: true) { $0.step() }; step() }

    private func step() {
        let t = CACurrentMediaTime() - began
        guard let pose = Self.pose(at: t, stay: stay) else { return rest() }
        if let before, t < Self.there {
            var turn = Self.settled
            let isOld = t < 0.08
            turn.sign = CGFloat(isOld ? 1 - t / 0.08 : 1 - pow(1 - min(1, (t - 0.08) / 0.12), 3))
            button?.image = Ink.menuIcon(turn, isOld ? before.icon : icon, isOld ? before.ink : ink)
        } else {
            button?.image = Ink.menuIcon(pose, icon, ink)
            if t >= Self.there, t < stay { schedule(stay - t, repeats: false) { $0.move() } }
        }
    }

    private func rest() {
        timer?.invalidate()
        (timer, before) = (nil, nil)
        button?.image = Ink.menuIcon
    }
}
