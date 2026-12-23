import AppKit
import ScreenCaptureKit

extension NSScreen {
    var displayID: CGDirectDisplayID { (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0 }
    static func with(_ id: CGDirectDisplayID) -> NSScreen? { screens.first { $0.displayID == id } }
}

/// Takes pictures of the screen, leaving out the windows Pluck draws over it.
enum ScreenGrabber {
    static var isAllowed: Bool {
        #if DEBUG
        if Place.defaults.bool(forKey: "pretendDenied") { return false }
        if Place.defaults.bool(forKey: "pretendAllowed") { return true }
        #endif
        return CGPreflightScreenCaptureAccess()
    }

    static func content() async throws -> SCShareableContent {
        try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    }

    /// `rect` is in points from the top left of the display. Nil means all of it.
    static func image(of display: CGDirectDisplayID, rect: CGRect?, scale: CGFloat, hiding windows: Set<CGWindowID>, in content: SCShareableContent) async throws -> CGImage {
        guard let target = content.displays.first(where: { $0.displayID == display }) else { throw GrabError.displayGone }
        let filter = SCContentFilter(display: target, excludingWindows: content.windows.filter { windows.contains($0.windowID) })
        let configuration = SCStreamConfiguration()
        let area = rect ?? CGRect(x: 0, y: 0, width: target.width, height: target.height)
        configuration.sourceRect = area
        configuration.width = max(1, Int((area.width * scale).rounded()))
        configuration.height = max(1, Int((area.height * scale).rounded()))
        configuration.showsCursor = false
        configuration.captureResolution = .best
        configuration.colorSpaceName = CGColorSpace.sRGB
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
    }

    enum GrabError: LocalizedError {
        case displayGone
        var errorDescription: String? { "That display is no longer connected." }
    }
}
