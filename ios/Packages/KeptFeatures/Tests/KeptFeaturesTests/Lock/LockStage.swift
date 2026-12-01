#if canImport(AppKit)
import AppKit
import SwiftUI
import Testing
@testable import KeptUI

/// True when this process can open a window: there is a login session with a screen.
func lockHasScreenSession() -> Bool { CGSessionCopyCurrentDictionary() != nil }

/// A view in a borderless window far off screen on the Mac that runs the tests, where time passes
/// and a click lands: what the Android tests do with a Compose test rule and a still render cannot.
@MainActor
final class LockStage {
    let size: CGSize
    private let window: NSWindow
    private let host: NSHostingView<AnyView>

    init(size: CGSize = CGSize(width: 412, height: 915), reduceMotion: Bool = true, _ view: some View) {
        self.size = size
        _ = NSApplication.shared
        host = NSHostingView(rootView: AnyView(KeptTheme(reduceMotion: reduceMotion) { view }.frame(width: size.width, height: size.height)))
        window = NSWindow(contentRect: NSRect(origin: CGPoint(x: -20_000, y: -20_000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
    }

    /// A press at a point counted from the top left, held for `hold`.
    func click(x: Double, y: Double, hold: Duration = .milliseconds(40)) async throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try #require(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: x, y: size.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0
            ))
            window.sendEvent(event)
            try await Task.sleep(for: type == .leftMouseDown ? hold : .milliseconds(40))
        }
    }

    /// Lets the window draw and its views' tasks run.
    func settle(_ time: Duration = .milliseconds(120)) async throws {
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: time)
    }

    func close() { window.close() }
}

/// Waits for something a click or a task brings about.
@MainActor
func lockEventually(_ what: String, _ condition: () -> Bool) async throws {
    let clock = ContinuousClock()
    let deadline = clock.now + .seconds(180)
    while !condition() {
        try #require(clock.now < deadline, "never happened: \(what)")
        try await Task.sleep(for: .milliseconds(20))
    }
}
#endif
