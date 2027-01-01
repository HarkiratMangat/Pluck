import AppKit
import PluckCore

let arguments = CommandLine.arguments
if arguments.contains("--preflight") {
    // A new process sees a permission change at once; a running one may not.
    exit(ScreenGrabber.isAllowed ? 0 : 1)
}
if let i = arguments.firstIndex(of: "--look"), arguments.count > i + 1, let door = MacReader.Door(rawValue: arguments[i + 1]) {
    MainActor.assumeIsolated { MacReader.run(door) }
}
if let i = arguments.firstIndex(of: "--formula"), arguments.count > i + 1 {
    MainActor.assumeIsolated { FormulaReader.run(arguments[i + 1]) }
}
if arguments.dropFirst().first == "--read" {
    Task.detached {
        let end = await Command.run(Array(arguments.dropFirst(2)))
        // Not `exit`, which would clear away what a page needs that is still being read.
        fflush(nil)
        _exit(end)
    }
    dispatchMain()
}

if let i = arguments.firstIndex(of: "--draw-emoji"), arguments.count > i + 1 {
    exit(EmojiTable.draw(to: URL(fileURLWithPath: arguments[i + 1])) ? 0 : 1)
}

MainActor.assumeIsolated {
    let delegate = AppDelegate()
    NSApplication.shared.delegate = delegate
    NSApplication.shared.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { NSApplication.shared.run() }
}
