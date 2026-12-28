import AppKit
import ImageIO
import SwiftUI

/// The desktop picture, small and blurred, for the ground of Pluck's own windows: whatever other window lies in between, only the
/// wallpaper comes through. macOS has nothing for this. Its materials show either every window behind, or one flat colour.
/// It is read from the file of the picture, never taken from the screen: macOS would show its sign for a recorded screen whenever
/// one of these windows opens. Where the file is out of reach, the flat colour of macOS stays.
@MainActor
enum Wallpaper {
    private static let store = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/com.apple.wallpaper")
    private static var ready: [String: CGImage] = [:]
    /// Who is waiting for a picture that is being read. A window and its small desktops all ask at once, and it is read once.
    private static var waiting: [String: [@MainActor (CGImage?) -> Void]] = [:]

    /// At once when it is known already, or a moment later. Nil when there is none that Pluck may read.
    static func find(for screen: NSScreen, _ done: @escaping @MainActor (CGImage?) -> Void) {
        let choice = choice(for: screen.displayID)
        guard let file = file(for: screen, choice) else { return done(nil) }
        let changed = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?.timeIntervalSince1970 ?? 0
        let which = CGImageSourceCreateWithURL(file as CFURL, nil).map { Daylight.picture(of: $0, isDark: choice?.isDark ?? isDark, stays: choice?.isDark != nil) } ?? 0, key = "\(file.path) \(changed) \(which)"
        if let known = ready[key] { return done(known) }
        waiting[key, default: []].append(done)
        guard waiting[key]?.count == 1 else { return }
        // A large picture takes up to half a second.
        DispatchQueue.global(qos: .userInitiated).async {
            let image = blurred(file, which)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if ready.count > 4 { ready.removeAll() }
                    ready[key] = image
                    waiting.removeValue(forKey: key)?.forEach { $0(image) }
                }
            }
        }
    }

    /// Which file it is. For whatever is not a plain picture macOS names only its default one, so the still that belongs to a moving
    /// wallpaper is looked up where the wallpapers keep it. That place isn't documented: whatever isn't there as expected is passed
    /// over, and rather no picture than a wrong one.
    private static var isDark: Bool { UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark" }
    private static func file(for screen: NSScreen, _ choice: Choice?) -> URL? {
        guard let named = NSWorkspace.shared.desktopImageURL(for: screen) else { return nil }
        if named.lastPathComponent == "DefaultDesktop.heic", let choice {
            if ["default", "image"].contains(choice.kind) { return named }
            let still = store.appendingPathComponent("aerials/thumbnails/\(choice.moving.map { version(of: $0, isDark: choice.isDark ?? isDark) } ?? "-").png")
            return FileManager.default.isReadableFile(atPath: still.path) ? still : nil
        }
        // Reading these would make macOS ask whether Pluck may look into them. A nicer window is not worth that question.
        let home = FileManager.default.homeDirectoryForCurrentUser, path = named.resolvingSymlinksInPath().path
        let asks = ["Desktop", "Documents", "Downloads", "Library/Mobile Documents", "Library/CloudStorage", "Library/Containers", "Library/Group Containers"].map { home.appendingPathComponent($0).path + "/" } + ["/Volumes/"]
        return asks.contains { path.hasPrefix($0) } || path.contains(".photoslibrary/") ? nil : named
    }

    /// Some moving wallpapers are a light and a dark one under one name.
    private static func version(of moving: String, isDark: Bool) -> String {
        guard let data = try? Data(contentsOf: store.appendingPathComponent("aerials/manifest/entries.json")), let list = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["assets"] as? [[String: Any]] else { return moving }
        let family = list.first { $0["id"] as? String == moving && $0["variant"] != nil }.flatMap { ($0["subcategories"] as? [String])?.first } ?? moving
        return list.first {
            let variant = $0["variant"] as? [String: String]
            return variant?["appearance"] == (isDark ? "dark" : "light") && variant?["orientation"] != "portrait" && ($0["subcategories"] as? [String])?.contains(family) == true
        }?["id"] as? String ?? moving
    }

    private struct Choice: Equatable {
        let kind: String, moving: String?
        /// Set when only the light or only the dark version is wanted.
        let isDark: Bool?
    }
    /// Nil when it can't be told, as when each Space has its own.
    private static func choice(for display: CGDirectDisplayID) -> Choice? {
        guard let data = try? Data(contentsOf: store.appendingPathComponent("Store/Index.plist")), let all = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        func read(_ place: Any?) -> Choice? {
            guard let place = place as? [String: Any], let set = (place["Linked"] ?? place["Desktop"]) as? [String: Any],
                  let first = ((set["Content"] as? [String: Any])?["Choices"] as? [[String: Any]])?.first, let provider = first["Provider"] as? String else { return nil }
            func open(_ data: Any?) -> [String: Any]? { (data as? Data).flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any] } }
            let about = open(first["Configuration"]), options = open((set["Content"] as? [String: Any])?["EncodedOptionValues"])?["values"] as? [String: Any]
            // Both stay behind when another kind is chosen, so only the one that belongs to this kind counts.
            let kind = provider.components(separatedBy: ".").last ?? provider, mode = (((options?[kind == "image" ? "style" : "appearanceMode"] as? [String: Any])?["picker"] as? [String: Any])?["_0"] as? [String: Any])?["id"] as? String
            return Choice(kind: kind, moving: (about?["assetID"] as? String).flatMap { UUID(uuidString: $0) == nil ? nil : $0 }, isDark: ["light": false, "dark": true][mode ?? ""])
        }
        let uuid = CGDisplayCreateUUIDFromDisplayID(display).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String } ?? ""
        guard let found = read((all["Displays"] as? [String: Any])?[uuid]) ?? read(all["AllSpacesAndDisplays"]) ?? read(all["SystemDefault"]) else { return nil }
        let spaces = (all["Spaces"] as? [String: Any] ?? [:]).values.compactMap { $0 as? [String: Any] }.compactMap { read(($0["Displays"] as? [String: Any])?[uuid]) ?? read($0["Default"]) }
        return spaces.allSatisfy { $0 == found } ? found : nil
    }

    /// Says when another wallpaper was chosen, which macOS tells nobody: the folder with its choices is written to.
    static func watch(_ changed: @escaping @MainActor () -> Void) -> DispatchSourceFileSystemObject? {
        let folder = open(store.appendingPathComponent("Store").path, O_EVTONLY)
        guard folder >= 0 else { return nil }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: folder, eventMask: .write, queue: .main)
        source.setEventHandler { MainActor.assumeIsolated { changed() } }
        source.setCancelHandler { close(folder) }
        source.resume()
        return source
    }

    /// 192 points wide, blurred until no shape is left, and a little more colourful, as macOS does under its own glass.
    nonisolated private static func blurred(_ file: URL, _ which: Int) -> CGImage? {
        let options = [kCGImageSourceCreateThumbnailFromImageIfAbsent: true, kCGImageSourceThumbnailMaxPixelSize: 256, kCGImageSourceCreateThumbnailWithTransform: true] as [CFString: Any]
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil), let small = CGImageSourceCreateThumbnailAtIndex(source, which, options as CFDictionary), small.width > 0 else { return nil }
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

/// A dynamic wallpaper is one file with several pictures, and a note inside about when each is shown: by light and dark mode, by the
/// clock, or by where the sun stands.
enum Daylight {
    static func picture(of file: CGImageSource, isDark: Bool, stays: Bool = false, at now: Date = Date(), in zone: TimeZone = .current) -> Int {
        let count = CGImageSourceGetCount(file)
        guard count > 1, let about = CGImageSourceCopyMetadataAtIndex(file, 0, nil) else { return 0 }
        func note(_ name: String) -> [String: Any]? {
            guard let text = CGImageMetadataCopyStringValueWithPath(about, nil, "apple_desktop:\(name)" as CFString) as String?, let data = Data(base64Encoded: text) else { return nil }
            return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        }
        func number(_ any: Any?) -> Double { (any as? NSNumber)?.doubleValue ?? 0 }
        var found = 0.0
        if stays, let modes = note("apr") ?? (note("solar") ?? note("h24"))?["ap"] as? [String: Any] {
            found = number(modes[isDark ? "d" : "l"])
        } else if let times = note("h24")?["ti"] as? [[String: Any]] {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            let c = calendar.dateComponents([.hour, .minute], from: now), day = (Double(c.hour!) + Double(c.minute!) / 60) / 24, order = times.sorted { number($0["t"]) < number($1["t"]) }
            // Before the first of the day it is still the last one of yesterday.
            found = number((order.last { number($0["t"]) <= day } ?? order.last)?["i"])
        } else if let places = note("solar")?["si"] as? [[String: Any]] {
            let sun = sun(at: now, in: zone)
            func off(_ p: [String: Any]) -> Double {
                let a = number(p["a"]) * .pi / 180, z = number(p["z"]) * .pi / 180
                return -(sin(a) * sin(sun.height) + cos(a) * cos(sun.height) * cos(z - sun.compass))
            }
            found = number(places.min { off($0) < off($1) }?["i"])
        } else if let modes = note("apr") { found = number(modes[isDark ? "d" : "l"]) }
        // Whatever the file claims: not a number and far too large a one included.
        return Int(exactly: found.rounded(.towardZero)).flatMap { (0..<count).contains($0) ? $0 : nil } ?? 0
    }

    /// Where the sun stands over the city that the time zone is named after, in radians. Near enough, and nobody has to be asked
    /// where they are.
    static func sun(at now: Date, in zone: TimeZone) -> (height: Double, compass: Double) {
        let list = (try? String(contentsOfFile: "/usr/share/zoneinfo/zone.tab", encoding: .utf8)) ?? ""
        let row = list.split(separator: "\n").lazy.map { $0.split(separator: "\t") }.first { $0.count > 2 && $0[2] == zone.identifier }
        /// Degrees and minutes, and seconds in some: +404251-0740023
        func angle(_ s: Substring, _ whole: Int) -> Double {
            let n = s.dropFirst(), d = Double(n.prefix(whole)) ?? 0, m = Double(n.dropFirst(whole).prefix(2)) ?? 0
            return (d + m / 60) * (s.first == "-" ? -1 : 1)
        }
        var north = 40.0, east = Double(zone.secondsFromGMT(for: now)) / 240
        if let place = row?[1], let split = place.dropFirst().firstIndex(where: { "+-".contains($0) }) { (north, east) = (angle(place[..<split], 2), angle(place[split...], 3)) }
        let days = now.timeIntervalSince1970 / 86400 - 10957.5, r = Double.pi / 180
        let g = (357.529 + 0.98560028 * days) * r, l = (280.459 + 0.98564736 * days + 1.915 * sin(g) + 0.020 * sin(2 * g)) * r, tilt = 23.439 * r
        let up = asin(sin(tilt) * sin(l)), along = atan2(cos(tilt) * sin(l), cos(l))
        let turn = (280.46062 + 360.98564737 * days + east) * r - along, lat = north * r
        let height = asin(sin(lat) * sin(up) + cos(lat) * cos(up) * cos(turn))
        return (height, atan2(-sin(turn) * cos(up), sin(up) * cos(lat) - cos(up) * sin(lat) * cos(turn)))
    }
}

/// Stands still behind the window, like the desktop itself: moving the window shows another part of it.
/// While a window is dragged macOS moves it alone and tells its app only ten times a second, which is seen as stutter. So for as
/// long as it moves, its place is asked for with every picture the display shows, and the ground follows softly.
struct WallpaperGround: NSViewRepresentable {
    func makeNSView(context: Context) -> Pane { Pane() }
    func updateNSView(_ v: Pane, context: Context) {}

    @MainActor
    final class Pane: NSView {
        private let picture = CALayer(), veil = CALayer()
        /// Under it, until the picture is there and where there is none: the material that takes one flat colour from the wallpaper.
        private let plain = NSVisualEffectView()
        private var watching: [NSObjectProtocol] = [], choices: DispatchSourceFileSystemObject?
        private var shown: CGImage?
        /// Where the picture lies in this view, and where it should. They differ only while the window moves.
        private var lies: CGPoint?, goal = CGPoint.zero
        private var beat: CADisplayLink?, quiet = 0.0
        /// How far behind it may be, in seconds.
        private static let softness = 0.05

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
            choices?.cancel()
            choices = nil
            beat?.invalidate()
            beat = nil
            guard let window else { return }
            func watch(_ name: Notification.Name, _ from: Any?, in center: NotificationCenter = .default, _ act: @escaping @MainActor (Pane) -> Void) {
                watching.append(center.addObserver(forName: name, object: from, queue: .main) { [weak self] _ in MainActor.assumeIsolated { if let self { act(self) } } })
            }
            watch(NSWindow.willMoveNotification, window) { $0.follow() }
            watch(NSWindow.didMoveNotification, window) { $0.follow() }
            // It is written down before it is in place.
            choices = Wallpaper.watch { [weak self] in DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self?.look() } }
            watch(NSWindow.didBecomeKeyNotification, window) { $0.look() }
            watch(NSWindow.didChangeScreenNotification, window) { $0.look() }
            watch(NSWorkspace.activeSpaceDidChangeNotification, nil, in: NSWorkspace.shared.notificationCenter) { $0.look() }
            look()
        }
        override func setFrameSize(_ new: NSSize) { super.setFrameSize(new); place() }
        override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); place(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.look() } }

        #if DEBUG
        /// Every picture of a drag: when, where the ground should lie, and where it does.
        static var trace: [(time: Double, goal: Double, lies: Double)] = [], told = 0
        #endif
        private func look() {
            guard let screen = window?.screen ?? NSScreen.main else { return }
            Wallpaper.find(for: screen) { [weak self] image in
                guard let self, image !== shown else { return }
                if shown != nil, image != nil {
                    let change = CATransition()
                    (change.type, change.duration) = (.fade, 0.24)
                    picture.add(change, forKey: "change")
                }
                shown = image
                picture.contents = image
                let soft = CABasicAnimation(keyPath: "opacity")
                (soft.fromValue, soft.toValue, soft.duration) = (picture.presentation()?.opacity ?? picture.opacity, image == nil ? 0 : 1, 0.24)
                picture.opacity = image == nil ? 0 : 1
                picture.add(soft, forKey: "soft")
                place()
            }
        }

        private func follow() {
            #if DEBUG
            Self.told += 1
            #endif
            guard Self.isHeld, beat == nil, shown != nil, window?.isVisible == true, window?.inLiveResize == false else {
                // Let go, or moved by something else than a hand: now the app knows best.
                if beat != nil, !Self.isHeld, let now = known() { goal = now }
                return place()
            }
            quiet = 0
            beat = displayLink(target: self, selector: #selector(moves))
            beat?.add(to: .main, forMode: .common)
        }
        private static var isHeld: Bool { NSEvent.pressedMouseButtons & 1 != 0 }

        /// Where the picture belongs, going by what the app knows about its window.
        private func known() -> CGPoint? {
            guard let window, let screen = window.screen ?? NSScreen.main else { return nil }
            let me = window.convertToScreen(convert(bounds, to: nil))
            return CGPoint(x: screen.frame.minX - me.minX, y: screen.frame.minY - me.minY)
        }

        /// Going by the window server, which knows it at every moment of a drag. In Mission Control it tells where the small picture
        /// of the window is instead, so it is only asked while the button is down, and only believed about a window of full size.
        private func seen() -> CGPoint? {
            guard Self.isHeld, let window, let screen = window.screen ?? NSScreen.main, let top = NSScreen.screens.first?.frame.maxY,
                  let about = (CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(window.windowNumber)) as? [[CFString: Any]])?.first,
                  let place = about[kCGWindowBounds].flatMap({ CGRect(dictionaryRepresentation: $0 as! CFDictionary) }),
                  abs(place.width - window.frame.width) < 2, abs(place.height - window.frame.height) < 2 else { return nil }
            let inside = convert(bounds, to: nil).origin
            return CGPoint(x: screen.frame.minX - place.minX - inside.x, y: screen.frame.minY - (top - place.maxY) - inside.y)
        }

        @objc private func moves(_ link: CADisplayLink) {
            guard window != nil, let size = (window?.screen ?? NSScreen.main)?.frame.size else { return stay() }
            goal = seen() ?? goal
            let step = link.targetTimestamp - link.timestamp, from = lies ?? goal, part = 1 - exp(-step / Self.softness)
            let now = CGPoint(x: from.x + (goal.x - from.x) * part, y: from.y + (goal.y - from.y) * part)
            lies = now
            picture.frame = CGRect(origin: now, size: size)
            #if DEBUG
            Self.trace.append((link.timestamp, goal.x, now.x))
            #endif
            quiet = Self.isHeld ? 0 : quiet + step
            if quiet > 0.25 { stay() }
        }

        private func stay() {
            beat?.invalidate()
            beat = nil
            place()
        }

        private func place() {
            guard let screen = window?.screen ?? NSScreen.main, window != nil else { return }
            if beat == nil {
                goal = known() ?? goal
                lies = goal
                picture.frame = CGRect(origin: goal, size: screen.frame.size)
            }
            veil.frame = bounds
            // With the tint over it, 23% of the wallpaper is left in light mode and 20% in dark.
            let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            veil.backgroundColor = shown == nil ? nil : isDark ? NSColor(white: 0.10, alpha: 0.42).cgColor : NSColor(white: 1, alpha: 0.64).cgColor
        }
    }
}
