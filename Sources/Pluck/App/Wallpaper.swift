import AppKit
import ImageIO
import SwiftUI

/// The desktop picture, small and blurred, for the ground of Pluck's own windows: whatever other window lies in between, only the
/// wallpaper comes through. macOS has nothing for this. Its materials show either every window behind, or one flat colour.
/// It is read from the file of the picture, never taken from the screen.
@MainActor
enum Wallpaper {
    struct Picture { let image: CGImage, path: String }
    private static var ready: [String: CGImage] = [:]

    /// At once when it is known already, or a moment later. Nil when there is none that Pluck may read.
    static func find(for screen: NSScreen, _ done: @escaping @MainActor (CGImage?) -> Void) {
        guard let file = file(for: screen) else { return done(nil) }
        let changed = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?.timeIntervalSince1970 ?? 0, key = "\(file.path) \(changed)"
        if let known = ready[key] { return done(known) }
        // A large picture takes up to half a second.
        DispatchQueue.global(qos: .userInitiated).async {
            let image = blurred(file)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if ready.count > 4 { ready.removeAll() }
                    ready[key] = image
                    done(image)
                }
            }
        }
    }

    /// Which file it is. For its moving wallpapers macOS names only its default picture, so the still that belongs to each is looked
    /// up where the wallpapers keep it. That place isn't documented: whatever isn't there as expected is passed over.
    private static func file(for screen: NSScreen) -> URL? {
        let named = NSWorkspace.shared.desktopImageURL(for: screen), home = FileManager.default.homeDirectoryForCurrentUser
        if named == nil || named!.lastPathComponent == "DefaultDesktop.heic" {
            let folder = home.appendingPathComponent("Library/Application Support/com.apple.wallpaper")
            if let id = movingOne(in: folder.appendingPathComponent("Store/Index.plist"), display: screen.displayID) {
                let still = folder.appendingPathComponent("aerials/thumbnails/\(id).png")
                if FileManager.default.isReadableFile(atPath: still.path) { return still }
            }
        }
        // Reading these would make macOS ask whether Pluck may look into them. A nicer window is not worth that question.
        let asks = ["Desktop", "Documents", "Downloads", "Library/Mobile Documents", "Library/CloudStorage"].map { home.appendingPathComponent($0).path + "/" } + ["/Volumes/"]
        return named.flatMap { url in asks.contains { url.resolvingSymlinksInPath().path.hasPrefix($0) } ? nil : url }
    }

    private static func movingOne(in index: URL, display: CGDirectDisplayID) -> String? {
        guard let data = try? Data(contentsOf: index), let all = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        let uuid = CGDisplayCreateUUIDFromDisplayID(display).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String } ?? ""
        for place in [(all["Displays"] as? [String: Any])?[uuid], all["AllSpacesAndDisplays"], all["SystemDefault"]] {
            guard let place = place as? [String: Any], let set = (place["Linked"] ?? place["Desktop"]) as? [String: Any], let choice = ((set["Content"] as? [String: Any])?["Choices"] as? [[String: Any]])?.first else { continue }
            guard choice["Provider"] as? String == "com.apple.wallpaper.choice.aerials", let raw = choice["Configuration"] as? Data,
                  let id = (try? PropertyListSerialization.propertyList(from: raw, format: nil) as? [String: Any])?["assetID"] as? String, UUID(uuidString: id) != nil else { return nil }
            return id
        }
        return nil
    }

    /// 192 points wide, blurred until no shape is left, and a little more colourful, as macOS does under its own glass.
    nonisolated private static func blurred(_ file: URL) -> CGImage? {
        let options = [kCGImageSourceCreateThumbnailFromImageIfAbsent: true, kCGImageSourceThumbnailMaxPixelSize: 256, kCGImageSourceCreateThumbnailWithTransform: true] as [CFString: Any]
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil), let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary), small.width > 0 else { return nil }
        let w = 192, h = max(1, 192 * small.height / small.width)
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.interpolationQuality = .high
        c.draw(small, in: CGRect(x: 0, y: 0, width: w, height: h))
        let bytes = c.data!.assumingMemoryBound(to: UInt8.self)
        var p = (0..<w * h * 4).map { Float(bytes[$0]) }, q = p
        let r = 6
        /// Three plain averages one after the other are as good as a soft blur.
        func run(_ from: [Float], _ to: inout [Float], lines: Int, length: Int, step: Int, next: Int) {
            for l in 0..<lines { for channel in 0..<3 {
                let o = l * next + channel
                var sum: Float = 0
                for k in -r...r { sum += from[o + min(length - 1, max(0, k)) * step] }
                for i in 0..<length { to[o + i * step] = sum / Float(2 * r + 1); sum += from[o + min(length - 1, i + r + 1) * step] - from[o + max(0, i - r) * step] }
            } }
        }
        for _ in 0..<3 { run(p, &q, lines: h, length: w, step: 4, next: w * 4); run(q, &p, lines: w, length: h, step: w * 4, next: 4) }
        for i in 0..<w * h {
            let grey = 0.30 * p[i * 4] + 0.59 * p[i * 4 + 1] + 0.11 * p[i * 4 + 2]
            for k in 0..<3 { bytes[i * 4 + k] = UInt8(min(255, max(0, grey + (p[i * 4 + k] - grey) * 1.6))) }
        }
        return c.makeImage()
    }
}

/// Stands still behind the window, like the desktop itself: moving the window shows another part of it.
struct WallpaperGround: NSViewRepresentable {
    func makeNSView(context: Context) -> Pane { Pane() }
    func updateNSView(_ v: Pane, context: Context) {}

    @MainActor
    final class Pane: NSView {
        private let picture = CALayer(), veil = CALayer()
        /// Under it, until the picture is there and where there is none: the material that takes one flat colour from the wallpaper.
        private let plain = NSVisualEffectView()
        private var watching: [NSObjectProtocol] = []
        private var shown: CGImage?

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            layer?.masksToBounds = true
            (plain.material, plain.blendingMode, plain.state, plain.autoresizingMask) = (.windowBackground, .behindWindow, .active, [.width, .height])
            addSubview(plain)
            let top = NSView()
            top.wantsLayer = true
            top.autoresizingMask = [.width, .height]
            addSubview(top)
            picture.contentsGravity = .resizeAspectFill
            picture.masksToBounds = true
            picture.opacity = 0
            for l in [picture, veil] { l.actions = ["position": NSNull(), "bounds": NSNull(), "backgroundColor": NSNull(), "contents": NSNull()]; top.layer?.addSublayer(l) }
        }
        required init?(coder: NSCoder) { fatalError("not used") }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            watching.forEach { NotificationCenter.default.removeObserver($0); NSWorkspace.shared.notificationCenter.removeObserver($0) }
            watching = []
            guard let window else { return }
            func watch(_ name: Notification.Name, _ from: Any?, in center: NotificationCenter = .default, _ act: @escaping @MainActor (Pane) -> Void) {
                watching.append(center.addObserver(forName: name, object: from, queue: .main) { [weak self] _ in MainActor.assumeIsolated { if let self { act(self) } } })
            }
            watch(NSWindow.didMoveNotification, window) { $0.place() }
            // Nobody says when the wallpaper changes. Coming back to the window is a good moment to look.
            watch(NSWindow.didBecomeKeyNotification, window) { $0.look() }
            watch(NSWindow.didChangeScreenNotification, window) { $0.look() }
            watch(NSWorkspace.activeSpaceDidChangeNotification, nil, in: NSWorkspace.shared.notificationCenter) { $0.look() }
            look()
        }
        override func setFrameSize(_ new: NSSize) { super.setFrameSize(new); place() }
        override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); place() }

        #if DEBUG
        /// To compare with what macOS does by itself.
        static var isFlat = false
        #endif
        private func look() {
            #if DEBUG
            if Self.isFlat { return }
            #endif
            guard let screen = window?.screen ?? NSScreen.main else { return }
            Wallpaper.find(for: screen) { [weak self] image in
                guard let self, image !== shown else { return }
                shown = image
                picture.contents = image
                let soft = CABasicAnimation(keyPath: "opacity")
                (soft.fromValue, soft.toValue, soft.duration) = (picture.presentation()?.opacity ?? picture.opacity, image == nil ? 0 : 1, 0.24)
                picture.opacity = image == nil ? 0 : 1
                picture.add(soft, forKey: "soft")
                place()
            }
        }

        private func place() {
            guard let window, let screen = window.screen ?? NSScreen.main else { return }
            let me = window.convertToScreen(convert(bounds, to: nil))
            picture.frame = CGRect(x: screen.frame.minX - me.minX, y: screen.frame.minY - me.minY, width: screen.frame.width, height: screen.frame.height)
            veil.frame = bounds
            // As light, or as dark, as macOS makes what lies under its own glass.
            let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            veil.backgroundColor = shown == nil ? nil : isDark ? NSColor(white: 0.10, alpha: 0.42).cgColor : NSColor(white: 1, alpha: 0.52).cgColor
        }
    }
}
