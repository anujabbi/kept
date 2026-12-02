#if canImport(AppKit)
import AppKit
import Foundation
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

    /// A press at a point counted from the top left, held for `hold` seconds. The press and the
    /// release are one stretch of the main thread: the other suites, which share it and can hold
    /// it for seconds, get no turn in between that would outrun the views' own timers.
    func click(x: Double, y: Double, hold: TimeInterval = 0.05) throws {
        try send(.leftMouseDown, x, y)
        spin(hold)
        try send(.leftMouseUp, x, y)
        spin(0.05)
    }

    /// Clicks until `condition` holds, for a click that lands before the window is ready for it.
    func click(x: Double, y: Double, hold: TimeInterval = 0.05, until what: String, _ condition: () -> Bool) async throws {
        // A number of tries, not a time: see `lockAwait`.
        var tries = 0
        while true {
            try click(x: x, y: y, hold: hold)
            for _ in 0..<40 {
                if condition() { return }
                try await Task.sleep(for: .milliseconds(25))
            }
            tries += 1
            try #require(tries < 150, "never happened: \(what)")
        }
    }

    private func send(_ type: NSEvent.EventType, _ x: Double, _ y: Double) throws {
        let event = try #require(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: x, y: size.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0
        ))
        window.sendEvent(event)
    }

    /// Runs the main run loop for `seconds`, then a few turns more for what fell due meanwhile.
    private func spin(_ seconds: TimeInterval) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { RunLoop.main.run(mode: .default, before: min(end, Date().addingTimeInterval(0.02))) }
        for _ in 0..<3 { RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01)) }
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
    // A number of looks, not a time: see `lockAwait`.
    for _ in 0..<6_000 {
        if condition() { return }
        try await Task.sleep(for: .milliseconds(20))
    }
    Issue.record("never happened: \(what)")
    throw LockNeverHappened()
}

struct LockNeverHappened: Error {}
#endif
