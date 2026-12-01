import KeptCore
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// What the break page does: the rise and pop, the fade, petting, and its two buttons. At
/// 390 × 844, as on Android.
@MainActor
struct BreakBehaviourTests {
    private static let size = CGSize(width: 390, height: 844)

    /// Sprig's body colour in the art: a run of it in a render says where Sprig stands.
    private static let body = (r: 0x8B, g: 0x7C, b: 0xF6)

    /// The page drawn with its intro pinned at `ms`, and where Sprig's dome tops out, in points.
    private func sprigTop(atMs ms: Int?, reduceMotion: Bool = false) throws -> Double? {
        let name = "break_intro_\(ms.map(String.init) ?? "end")_\(reduceMotion)"
        let view = KeptTheme(reduceMotion: reduceMotion) {
            BreakLockScreen(state: BreakFixtures.normal, secondsLeft: 60, onCancel: {}, onConfirm: {}, playIntro: ms != nil, frozenAtMs: ms)
        }
        try Render.png(view.environment(\.keptStaticRender, true).environment(\.displayScale, Shot.scale), width: Self.size.width, height: Self.size.height, scale: Shot.scale, name: name)
        let pixels = try #require(GoldenPixels(try LockShots.image(name)))
        return pixels.sprigBody(Self.body).map { Double($0.top) / Shot.scale }
    }

    /// The white bubble's width in a render pinned at `ms`: the widest run of white in the sky.
    private func bubbleWidth(atMs ms: Int?) throws -> Double {
        _ = try sprigTop(atMs: ms)
        let pixels = try #require(GoldenPixels(try LockShots.image("break_intro_\(ms.map(String.init) ?? "end")_false")))
        var widest = 0
        for y in stride(from: Int(120 * Shot.scale), to: Int(300 * Shot.scale), by: 2) {
            var run = 0
            for x in 0..<pixels.width / 2 {
                if pixels.distance(x, y, from: (255, 255, 255)) <= 2 { run += 1; widest = max(widest, run) } else { run = 0 }
            }
        }
        return Double(widest) / Shot.scale
    }

    @Test func sprigRisesFromBehindTheHill() throws {
        let from = Double(BreakSprig.riseFromDp)
        #expect(BreakIntro.riseDp(0) == from, "starts 260 down")
        #expect(BreakIntro.riseDp(BreakIntro.riseDelayMs - 50) == from, "waits 0.3s")
        #expect(BreakIntro.riseDp(BreakIntro.riseDelayMs - 50 + 500) < 200, "rising at 0.75s: \(BreakIntro.riseDp(750))")
        #expect(abs(BreakIntro.riseDp(BreakIntro.riseDelayMs + BreakIntro.riseMs)) <= 1, "risen by 1.3s")
        #expect(BreakIntro.riseDp(BreakIntro.endMs) == 0)

        // And on the page: at the start Sprig is behind the hill; by 1.3s it stands where a page
        // with no intro has it; on the way it is lower.
        #expect(try sprigTop(atMs: 0) == nil, "Sprig shows before it has risen")
        let risen = try #require(try sprigTop(atMs: 1_300))
        let rest = try #require(try sprigTop(atMs: nil))
        #expect(abs(risen - rest) <= 1, "risen by 1.3s: \(risen), at rest \(rest)")
        // On the way up it is lower by what the curve says.
        let lower = BreakIntro.riseDp(600)
        #expect(lower > 5 && lower < 100)
        let rising = try #require(try sprigTop(atMs: 600))
        #expect(abs(rising - rest - lower) <= 2, "at 0.6s Sprig is \(rising - rest) lower, the curve says \(lower)")
    }

    @Test func theBubblePopsAt1200ms() throws {
        #expect(BreakIntro.pop(BreakIntro.popDelayMs - 100).alpha == 0)
        #expect(BreakIntro.pop(BreakIntro.popDelayMs - 100).scale == BreakIntro.popFromScale)
        #expect(BreakIntro.pop(BreakIntro.popDelayMs + BreakIntro.popMs + 100).scale == 1)
        #expect(BreakIntro.pop(BreakIntro.popDelayMs + BreakIntro.popMs + 100).alpha == 1)
        // The curve overshoots on the way: the bubble is briefly a little larger than life.
        #expect(BreakIntro.pop(BreakIntro.popDelayMs + 200).scale > 1)

        let before = try bubbleWidth(atMs: BreakIntro.popDelayMs - 100)
        let after = try bubbleWidth(atMs: BreakIntro.popDelayMs + BreakIntro.popMs + 100)
        #expect(before < after * 0.5, "bubble \(before) wide before 1.2s, \(after) after")
        let later = try bubbleWidth(atMs: BreakIntro.popDelayMs + BreakIntro.popMs + 100 + 2_000)
        #expect(abs(later - after) <= 0.5, "stays")
    }

    @Test func reduceMotionShowsSprigAndTheBubbleAtOnce() throws {
        // Pinned at the very start, reduce motion still draws the end: Sprig in place.
        let reduced = try #require(try sprigTop(atMs: 0, reduceMotion: true))
        let rest = try #require(try sprigTop(atMs: nil))
        #expect(abs(reduced - rest) <= 1)
    }

    @Test func aRecreatedScreenDoesNotReplayTheRise() throws {
        // `playIntro` false: Sprig stands where the design has it, its box 116 under the status
        // bar, and its dome (drooping, so a little under the 34/120 it stands at) in the box's top half.
        let rest = try #require(try sprigTop(atMs: nil))
        let frame = BreakFrame.of(size: Self.size, insets: WindowInsets(), fontScale: 1, displayScale: Shot.scale)
        #expect(frame.spot.sprigTopDp == BreakSprig.designTopDp)
        let top = Double(BreakSprig.designTopDp), side = Double(frame.spot.sprigDp)
        #expect(rest > top + side * 34 / 120 - 1 && rest < top + side / 2, "Sprig's dome is at \(rest)")
    }

    @Test func pettingStopsTheTear() {
        let m = SprigMotion()
        func tear() -> Double { SprigFrame.of(pose: .droop, stage: SprigLook.stage(.bloom), outfit: SprigLook.outfit(.bloom), tear: true, s: m).tearAlpha }
        func watch(_ seconds: Double) -> Double {
            var seen = 0.0
            for _ in 0..<Int(seconds * 10) {
                m.step(0.1)
                seen = max(seen, tear())
            }
            return seen
        }
        // The tear falls on a 1.8s loop; somewhere in it, it shows.
        #expect(watch(1.8) > 0, "a tear falls")
        m.press(0)
        m.move(fx: 0.5, fy: 0.5, dragPx: 0)
        m.move(fx: 0.55, fy: 0.5, dragPx: 15)
        m.move(fx: 0.6, fy: 0.5, dragPx: 15)
        _ = watch(0.6)
        #expect(watch(1.8) == 0, "no tear while petted")
        m.release()
        _ = watch(1.0)
        #expect(watch(1.8) > 0, "the tear comes back when let go")
    }

    @Test func buttonsGoBackAndUnlockOnlyAtZero() {
        let state = BreakFixtures.state(breakMinutes: 15)
        let waiting = BreakFace.of(state: state, secondsLeft: 60)
        #expect(BreakCopy.headline == "Break the lock?")
        #expect(waiting.clockLabel == "You can unlock in")
        #expect(waiting.clock == "1:00")
        #expect(waiting.unlock == "Unlock anyway (60s)")
        #expect(!waiting.unlockEnabled)
        #expect(BreakCopy.goBack == "Never mind, go back")

        let ready = BreakFace.of(state: state, secondsLeft: 0)
        #expect(ready.clockLabel == "You can unlock now")
        #expect(ready.clock == "0:00")
        #expect(ready.unlock == "Unlock for 15 min")
        #expect(ready.unlockEnabled)
    }

    @Test func costsUseRealValuesAndTheFourthBreakIsTheLastResort() {
        #expect(BreakCopy.costsTitle == "What it costs")
        let normal = BreakFace.of(state: BreakFixtures.state(breaksUsed: 2, streak: 7), secondsLeft: 60).costs
        #expect(normal == .normal(rows: [
            BreakCosts.Row(kind: .wilt, text: "Sprig drops a level and wilts until tomorrow."),
            BreakCosts.Row(kind: .streak, text: "Your 7 day streak stays."),
            BreakCosts.Row(kind: .breaks, text: "0 of 3 breaks left this week."),
        ]))

        let last = BreakFace.of(state: BreakFixtures.state(breaksUsed: 3, streak: 7), secondsLeft: 60).costs
        #expect(last == .lastResort(
            callout: "This is your fourth break this week, the last resort.",
            line: "Today is written off. It won't count toward your 7 day streak, and your shield can't save it."
        ))
    }
}

#if canImport(AppKit)
/// The break page in a window, where its task runs and a click lands.
@MainActor
@Suite(.serialized, .enabled(if: lockHasScreenSession()))
struct BreakLiveTests {
    // At 412 × 915: "Never mind, go back" is 60 tall over the 52 of "Unlock", 6 apart, 28 above the bottom.
    private let goBackY = 915.0 - 28 - 52 - 6 - 30
    private let unlockY = 915.0 - 28 - 26

    private func introStarts(reduceMotion: Bool, playIntro: Bool) async throws -> Int {
        var starts = 0
        let stage = LockStage(reduceMotion: reduceMotion, BreakLockScreen(
            state: BreakFixtures.normal, secondsLeft: 60, onCancel: {}, onConfirm: {}, playIntro: playIntro, onIntroStarted: { starts += 1 }
        ))
        defer { stage.close() }
        // The page's task runs once the window has drawn; give it a while on a busy main actor.
        if playIntro { try await lockEventually("the intro to start") { starts > 0 } }
        try await stage.settle(.milliseconds(300))
        return starts
    }

    @Test func theRiseIsPlayedOnce() async throws {
        #expect(try await introStarts(reduceMotion: false, playIntro: true) == 1, "played once")
    }

    @Test func withReduceMotionTheRiseCountsAsPlayed() async throws {
        #expect(try await introStarts(reduceMotion: true, playIntro: true) == 1, "the rise counts as played")
    }

    @Test func aRecreatedScreenDoesNotReplayTheRise() async throws {
        #expect(try await introStarts(reduceMotion: false, playIntro: false) == 0)
    }

    @Test func buttonsGoBackAndUnlockOnlyAtZero() async throws {
        var cancels = 0
        var confirms = 0
        let state = BreakFixtures.state(breakMinutes: 15)
        let waiting = LockStage(BreakLockScreen(state: state, secondsLeft: 60, onCancel: { cancels += 1 }, onConfirm: { confirms += 1 }))
        try await waiting.settle()
        try await waiting.click(x: 206, y: goBackY, until: "Never mind, go back") { cancels > 0 }
        try waiting.click(x: 206, y: unlockY)
        try await waiting.settle()
        #expect(confirms == 0, "Unlock does nothing while the minute runs")
        waiting.close()

        let ready = LockStage(BreakLockScreen(state: state, secondsLeft: 0, onCancel: { cancels += 1 }, onConfirm: { confirms += 1 }))
        defer { ready.close() }
        try await ready.settle()
        let cancelled = cancels
        try await ready.click(x: 206, y: unlockY, until: "Unlock for 15 min") { confirms > 0 }
        #expect(cancels == cancelled)
    }
}
#endif
