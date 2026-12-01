#if canImport(AppKit)
import AppKit
import KeptCore
import SwiftUI
import Testing
@testable import KeptUI

/// True when this process can open a window: there is a login session with a screen.
private func hasScreenSession() -> Bool { CGSessionCopyCurrentDictionary() != nil }

/// The moment in a window on the Mac that runs the tests, where time passes and a click lands:
/// what `MomentsBehaviourTest.kt` checks of the "Promise kept" moment's clock and its tap, which
/// a still render cannot show. The window is off screen, and the suite is skipped where there is
/// no screen session to open one in.
///
/// Nothing here depends on how long a step takes, only on what happens in the end: every other
/// suite shares the main actor with these tests and can hold it for a second at a time.
@MainActor
@Suite(.serialized, .enabled(if: hasScreenSession()))
struct MomentsLiveTests {
    /// What a hosted moment did.
    @MainActor
    final class Probe {
        var started = 0
        var readerStarted = 0
        var carriedOn = 0
        var appeared = false
        /// Every clock the reader handed out, oldest first.
        var clocks: [MomentClock] = []
    }

    /// A view in a borderless window far off screen.
    @MainActor
    final class Stage {
        static let size = CGSize(width: 412, height: 915)
        let window: NSWindow
        private let host: NSHostingView<AnyView>

        init(_ view: some View) {
            _ = NSApplication.shared
            host = NSHostingView(rootView: AnyView(view))
            window = NSWindow(contentRect: NSRect(origin: CGPoint(x: -20_000, y: -20_000), size: Self.size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            host.layoutSubtreeIfNeeded()
        }

        /// The same views with new values, as a parent that draws itself again gives them.
        func show(_ view: some View) {
            host.rootView = AnyView(view)
            host.layoutSubtreeIfNeeded()
        }

        /// A click at a point counted from the top left, as the layout counts.
        func click(x: Double, y: Double) async throws {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: x, y: Self.size.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0
                ))
                window.sendEvent(event)
                try await Task.sleep(for: .milliseconds(30))
            }
        }

        func close() { window.close() }
    }

    /// Gives up after a number of looks, not after a time: with the whole suite running in parallel
    /// the render tests hold the main actor for seconds, and a clock would run out while this test
    /// was only waiting its turn.
    private func eventually(_ what: String, _ condition: () -> Bool) async throws {
        for _ in 0..<3_000 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        Issue.record("never happened: \(what)")
        throw NeverHappened()
    }

    private struct NeverHappened: Error {}

    /// The moment, and beside it a reader of its own whose clocks the probe keeps.
    private func moment(_ probe: Probe, reduceMotion: Bool, playIntro: Bool) -> some View {
        KeptTheme(reduceMotion: reduceMotion) {
            ZStack {
                PromiseKeptMoment(form: .bloom, streakDays: 12, onCarryOn: { probe.carriedOn += 1 }, playIntro: playIntro, onIntroStarted: { probe.started += 1 })
                MomentClockReader(playIntro: playIntro, onIntroStarted: { probe.readerStarted += 1 }) { clock in
                    let _ = probe.clocks.append(clock)
                    MomentPetals(clock: clock).allowsHitTesting(false)
                }
                Color.clear.allowsHitTesting(false).task { probe.appeared = true }
            }
        }
    }

    /// Waits until the views are on screen and their own first tasks have had their turn.
    private func settle(_ probe: Probe) async throws {
        try await eventually("the moment is on screen") { probe.appeared && !probe.clocks.isEmpty }
        try await Task.sleep(for: .milliseconds(100))
    }

    /// `promiseKeptPlaysItsMotionOnceAndNotWithReduceMotion`: the intro starts, tells its caller
    /// once, runs to `MomentMotion.endMs` and stops there, with no petals left. Being told
    /// meanwhile that the intro has played (`playIntro` turning false, as the view model does it)
    /// does not stop the one that is running.
    @Test func theIntroPlaysOnceAndStopsAtTheEnd() async throws {
        let probe = Probe()
        let stage = Stage(moment(probe, reduceMotion: false, playIntro: true))
        defer { stage.close() }
        // Before it is on screen the clock stands at the start: playing, not yet counting.
        let first = try #require(probe.clocks.first)
        #expect(first.playing && first.elapsed() == 0)

        try await eventually("the intro starts") { probe.started == 1 && probe.readerStarted == 1 }
        #expect(probe.clocks.contains { $0.playing && $0.ticking }, "a running clock was handed out")

        stage.show(moment(probe, reduceMotion: false, playIntro: false))
        let told = try #require(probe.clocks.last)
        #expect(told.playing, "the caller saying the intro has played does not stop it")

        try await eventually("the intro ends") { probe.clocks.last.map { !$0.ticking } ?? false }
        let last = try #require(probe.clocks.last)
        #expect(last.playing && last.elapsed() == MomentMotion.endMs, "it stands at the end")
        #expect(last.elapsed() >= MomentMotion.shower.endMs, "no petals are left falling")
        #expect(probe.started == 1 && probe.readerStarted == 1, "the caller is told once")
    }

    /// `anIntroThatHasPlayedDoesNotPlayAgain`.
    @Test func anIntroThatHasPlayedDoesNotPlayAgain() async throws {
        let probe = Probe()
        let stage = Stage(moment(probe, reduceMotion: false, playIntro: false))
        defer { stage.close() }
        try await settle(probe)
        #expect(probe.started == 0 && probe.readerStarted == 0)
        #expect(probe.clocks.allSatisfy { !$0.playing && !$0.ticking && $0.elapsed() == MomentMotion.endMs }, "the end state from the first frame, with no petals")
    }

    /// `reduceMotionShowsNoPetalsPopOrRing`.
    @Test func reduceMotionPlaysNothing() async throws {
        let probe = Probe()
        let stage = Stage(moment(probe, reduceMotion: true, playIntro: true))
        defer { stage.close() }
        try await settle(probe)
        #expect(probe.started == 0 && probe.readerStarted == 0, "nothing plays")
        #expect(probe.clocks.allSatisfy { !$0.playing && !$0.ticking && $0.elapsed() == MomentMotion.endMs })
    }

    /// `promiseKeptShowsTheCopyAndATapAnywhereCarriesOn`, the taps: on the headline, on Sprig
    /// (who still hops) and on the gold. The copy is in the goldens of `MomentsRenderTests`.
    @Test func aTapAnywhereCarriesOnAndSprigStillHops() async throws {
        // Whether a click made here reaches a view at all on this Mac.
        var landed = 0
        let control = Stage(Color.white.onTapGesture { landed += 1 })
        try await Task.sleep(for: .milliseconds(100))
        try await control.click(x: 100, y: 100)
        control.close()
        guard landed == 1 else {
            print("MomentsLiveTests: clicks do not reach a window here, so the tap is not checked")
            return
        }

        // A live Sprig under `tapAnywhere`: the touch is Sprig's, and the tap carries on all the same.
        var taps = 0
        let motion = SprigMotion()
        let sprig = Stage(
            SprigView(form: .bloom, pose: .cheer, motion: motion).frame(width: 260, height: 260)
                .frame(maxWidth: .infinity, maxHeight: .infinity).tapAnywhere { taps += 1 }
        )
        try await Task.sleep(for: .milliseconds(100))
        try await sprig.click(x: 206, y: 480)
        sprig.close()
        // The press is what starts the hop. The hop itself is over in about half a second, so on
        // a slow machine it has already ended by the time this line runs; the press is what is checked.
        #expect(motion.taps == 1, "Sprig takes the touch")
        #expect(taps == 1, "the tap on Sprig is heard by tapAnywhere")

        // The moment at 412 × 915: Sprig's box is 279...539 down, the headline under it.
        let probe = Probe()
        let stage = Stage(moment(probe, reduceMotion: true, playIntro: true))
        defer { stage.close() }
        try await settle(probe)
        try await stage.click(x: 206, y: 575)
        #expect(probe.carriedOn == 1, "a tap on the headline")
        try await stage.click(x: 206, y: 450)
        #expect(probe.carriedOn == 2, "a tap on Sprig carries on too (Sprig still hops)")
        try await stage.click(x: 3, y: 3)
        #expect(probe.carriedOn == 3, "a tap on the gold")
    }
}
#endif
