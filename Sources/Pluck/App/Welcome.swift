import SwiftUI

struct WelcomeView: View {
    var close: () -> Void
    @ObservedObject private var preferences = Preferences.shared
    @StateObject private var permission = Permission()
    @State private var startsAtLogin = LoginItem.isOn
    @State private var hasCaptured = false

    /// A picture can be read without the permission, and the window still has to ask for it.
    private var isDone: Bool { hasCaptured && permission.isGranted }
    private var shortcut: Shortcut? { preferences.shortcuts[.capture] }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Specimen(isRead: isDone)
                .frame(height: 216)
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.system(size: 20, weight: .semibold))
                    Text(detail).foregroundStyle(.secondary).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                }
                if isDone { Toggle("Start Pluck at login", isOn: $startsAtLogin).onChange(of: startsAtLogin) { _, on in try? LoginItem.set(on) } }
                HStack(spacing: 10) {
                    if permission.isGranted, !isDone, let shortcut {
                        HStack(spacing: 4) { ForEach(shortcut.symbols, id: \.self) { KeyCap($0) } }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(shortcut.symbols.joined(separator: " "))
                        Button("Change…") { Windows.shared.showSettings(.shortcuts) }.buttonStyle(.link)
                    }
                    Spacer()
                    buttons
                }
                .frame(minHeight: 28)
            }
            .padding(28)
        }
        .frame(width: 500)
        .onAppear { permission.watch() }
        .onDisappear { permission.stop() }
        .onReceive(NotificationCenter.default.publisher(for: .textDelivered)) { _ in hasCaptured = true }
    }

    private var title: String {
        if isDone { return "It’s on your clipboard" }
        if permission.isGranted { return "Try it on the text above" }
        return permission.needsRestart ? "One quick restart" : "Let Pluck see the screen"
    }

    private var detail: String {
        if isDone { return "Paste it anywhere. Pluck waits in the menu bar until you need it again." }
        if permission.isGranted { return (shortcut == nil ? "Press Capture Text" : "Press the shortcut") + ", drag across the text and let go. It works on anything you can see: images, videos, menus, error messages." }
        if permission.needsRestart { return "Screen recording is allowed now. Pluck has to restart before macOS lets it through." }
        return "macOS asks this of every app that reads the screen. Pluck looks only when you press its shortcut, and nothing leaves this Mac."
    }

    @ViewBuilder private var buttons: some View {
        if isDone {
            Button("Done") { close() }.keyboardShortcut(.defaultAction)
        } else if permission.isGranted {
            Button("Capture Text") { CaptureController.shared.begin() }.keyboardShortcut(.defaultAction)
        } else if permission.needsRestart {
            Button("Restart Pluck") { Permission.restart() }.keyboardShortcut(.defaultAction)
        } else {
            Button("Allow Screen Recording…") { Permission.ask() }.keyboardShortcut(.defaultAction)
        }
    }
}

struct KeyCap: View {
    var symbol: String
    init(_ symbol: String) { self.symbol = symbol }
    var body: some View {
        Text(symbol)
            .font(.system(size: 13, weight: .medium))
            .frame(minWidth: 16)
            .padding(.horizontal, 5).padding(.vertical, 4)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.separator, lineWidth: 0.5))
    }
}

/// A line of type on a paste-up sheet, held between crop marks: something real to capture.
private struct Specimen: View {
    var isRead: Bool
    private let paper = Color(nsColor: NSColor(srgbRed: 0.985, green: 0.99, blue: 0.995, alpha: 1))
    private let pencil = Color(nsColor: Ink.pencil)

    var body: some View {
        ZStack {
            paper
            Canvas { context, size in
                // The board's ruling, faint enough that the type stays the only thing to read.
                var grid = Path()
                for x in stride(from: 10, to: size.width, by: 20) { grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: size.height)) }
                for y in stride(from: 15, to: size.height, by: 20) { grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y)) }
                context.stroke(grid, with: .color(pencil.opacity(0.22)), lineWidth: 1)
            }
            Text("If you can see it,\nyou can copy it.")
                .font(.system(size: 30, weight: .medium, design: .serif))
                .tracking(-0.4)
                .multilineTextAlignment(.center)
                .foregroundStyle(.black)
                .padding(.horizontal, 26).padding(.vertical, 14)
                .background(isRead ? pencil.opacity(0.4) : paper)
                .overlay {
                    GeometryReader { g in
                        Path(Ink.cropMarks(around: CGRect(origin: .zero, size: g.size), gap: 5, length: 16))
                            .stroke(Color(nsColor: NSColor(srgbRed: 0.2, green: 0.62, blue: 0.8, alpha: 1)), lineWidth: 1.25)
                    }
                }
                .padding(.top, 14)
                .animation(.easeOut(duration: 0.2), value: isRead)
        }
        .clipped()
        .overlay(alignment: .bottom) { Rectangle().fill(.separator).frame(height: 0.5) }
        .environment(\.colorScheme, .light)
    }
}
