#if canImport(AppKit)
import AppKit
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// True when this process can open a window: there is a login session with a screen.
func hasScreenSession() -> Bool { CGSessionCopyCurrentDictionary() != nil }

/// A screen in a window on the Mac that runs the tests, where a click lands and a hold is held:
/// what the Android tests do with `performClick` and `longClick`. The window is far off screen.
/// A suite that uses it is skipped where there is no screen session to open one in.
///
/// The screen is drawn as a render test draws it (reduce motion on, the scroll laid out in place)
/// at 412 × 915 points, and every tagged view's place is recorded, so a test clicks a tag.
@MainActor
final class LiveStage {
    static let size = CGSize(width: 412, height: 915)
    let tags = Tags()
    private let window: NSWindow
    private let host: NSHostingView<AnyView>

    init(fontScale: Double = 1, @ViewBuilder _ content: () -> some View) {
        _ = NSApplication.shared
        host = NSHostingView(rootView: AnyView(EmptyView()))
        window = NSWindow(contentRect: NSRect(origin: CGPoint(x: -20_000, y: -20_000), size: Self.size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        show(fontScale: fontScale, content)
        window.orderFrontRegardless()
    }

    /// The same views with new values, as a parent that draws itself again gives them.
    func show(fontScale: Double = 1, @ViewBuilder _ content: () -> some View) {
        host.rootView = AnyView(
            KeptTheme(reduceMotion: true) {
                content().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(DaybreakColors.cream).recording(tags)
            }
            .environment(\.keptFontScale, fontScale)
            .environment(\.keptStaticRender, true)
            .frame(width: Self.size.width, height: Self.size.height)
        )
        host.layoutSubtreeIfNeeded()
    }

    /// Waits `seconds` on a timer of the main run loop. The other suites share the main thread
    /// with these tests and can hold it for a second at a time; a timer set later than one of the
    /// window's own (a long press's, say) still fires after it however late both are.
    private func pause(_ seconds: Double) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            RunLoop.main.add(Timer(timeInterval: seconds, repeats: false) { _ in continuation.resume() }, forMode: .common)
        }
    }

    /// Lets the views take in what just happened.
    func settle() async {
        host.layoutSubtreeIfNeeded()
        await pause(0.05)
        host.layoutSubtreeIfNeeded()
    }

    private func send(_ type: NSEvent.EventType, x: Double, y: Double) throws {
        let event = try #require(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: x, y: Self.size.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0
        ))
        window.sendEvent(event)
    }

    /// A click at a point counted from the top left, as the layout counts. Down and up with
    /// nothing in between, so no other test's work can come between them.
    func click(x: Double, y: Double) async throws {
        try send(.leftMouseDown, x: x, y: y)
        try send(.leftMouseUp, x: x, y: y)
        await settle()
    }

    /// A click in the middle of the view tagged `tag`.
    func click(_ tag: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let frame = try tags.frame(tag, sourceLocation: sourceLocation)
        try await click(x: frame.midX, y: frame.midY)
    }

    /// A press held in the middle of the view tagged `tag` for longer than a long press takes.
    func longClick(_ tag: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let frame = try tags.frame(tag, sourceLocation: sourceLocation)
        try send(.leftMouseDown, x: frame.midX, y: frame.midY)
        await pause(0.8)
        try send(.leftMouseUp, x: frame.midX, y: frame.midY)
        await settle()
    }

    func close() { window.close() }

    /// Whether a click made here reaches a view at all on this Mac.
    private static func clicksLand() async throws -> Bool {
        var landed = 0
        let control = LiveStage { Color.white.onTapGesture { landed += 1 } }
        defer { control.close() }
        await control.settle()
        try await control.click(x: 100, y: 100)
        if landed != 1 { print("LiveStage: clicks do not reach a window here, so taps are not checked") }
        return landed == 1
    }

    private static var landing: Bool?
    private static var turn: Task<Void, Never>?

    /// Runs `body`, which taps, when taps can be made here: there is a screen session and a click
    /// reaches a window. One at a time, so two tests never have a button down at once. Where taps
    /// cannot be made the test says so and checks nothing.
    static func whenClicksLand(_ body: @MainActor () async throws -> Void) async throws {
        guard hasScreenSession() else {
            print("LiveStage: no screen session here, so taps are not checked")
            return
        }
        let previous = turn
        let (done, finish) = AsyncStream<Void>.makeStream()
        turn = Task { for await _ in done {} }
        await previous?.value
        defer { finish.finish() }
        if landing == nil { landing = try await clicksLand() }
        if landing == true { try await body() }
    }
}
#endif
