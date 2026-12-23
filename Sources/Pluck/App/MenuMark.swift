import AppKit

/// The menu bar icon's answer to a copy that worked: the crop marks close on the letter, let go of a tick, and a moment later
/// everything is as it was. Under a second, and nothing runs in between.
@MainActor
final class MenuMark {
    private weak var button: NSStatusBarButton?
    private var timer: Timer?
    private var began: CFTimeInterval = 0
    init(_ button: NSStatusBarButton?) { self.button = button }

    static let length = 1.05

    func copied() {
        timer?.invalidate()
        began = CACurrentMediaTime()
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            button?.image = Ink.menuIcon(grip: 0, tick: 1, letter: 0)
            schedule(Self.length, repeats: false) { $0.rest() }
        } else {
            schedule(1 / 40, repeats: true) { $0.step() }
            step()
        }
    }

    private func schedule(_ seconds: TimeInterval, repeats: Bool, _ work: @escaping @MainActor (MenuMark) -> Void) {
        let t = Timer(timeInterval: seconds, repeats: repeats) { [weak self] t in MainActor.assumeIsolated { if let self { work(self) } else { t.invalidate() } } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    struct Pose: Equatable { var grip: CGFloat = 0, tick: CGFloat = 0, letter: CGFloat = 1 }

    /// How far each part is at a moment. Nil once it is over.
    static func pose(at t: Double) -> Pose? {
        guard t < length else { return nil }
        func ease(_ from: Double, _ to: Double) -> CGFloat { let c = min(1, max(0, (t - from) / (to - from))); return CGFloat(c * c * (3 - 2 * c)) }
        // Close on the letter, open again with the tick. The letter goes while the tick comes, and the other way round at the end.
        return Pose(grip: ease(0, 0.11) - ease(0.11, 0.3), tick: t < 0.09 ? 0 : max(0.02, ease(0.09, 0.32)), letter: 1 - ease(0.07, 0.19) + ease(0.85, length - 0.02))
    }

    private var shown = Pose()
    private func step() {
        guard let pose = Self.pose(at: CACurrentMediaTime() - began) else { return rest() }
        if pose != shown { button?.image = Ink.menuIcon(grip: pose.grip, tick: pose.tick, letter: pose.letter) }
        shown = pose
    }

    private func rest() {
        timer?.invalidate()
        timer = nil
        shown = Pose()
        button?.image = Ink.menuIcon
    }
}
