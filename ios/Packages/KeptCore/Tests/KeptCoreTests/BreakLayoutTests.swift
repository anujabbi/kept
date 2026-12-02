import Testing
@testable import KeptCore

/// Port of `BreakLayoutTest.kt`. Break the lock (`A4-Break`, spec Break the lock): the fade, the
/// countdown, the copy and the layout.
struct BreakLayoutTests {
    @Test func saturationFadesFromOneToAQuarter() {
        #expect(abs(BreakFade.saturation(secondsLeft: 60) - 1) <= 1e-6)
        #expect(abs(BreakFade.saturation(secondsLeft: 30) - 0.625) <= 1e-6)
        #expect(abs(BreakFade.saturation(secondsLeft: 0) - 0.25) <= 1e-6)
    }

    @Test func bubbleTextAlphaFadesFromOneTo035() {
        #expect(abs(BreakFade.voiceAlpha(secondsLeft: 60) - 1) <= 1e-6)
        #expect(abs(BreakFade.voiceAlpha(secondsLeft: 30) - 0.675) <= 1e-6)
        #expect(abs(BreakFade.voiceAlpha(secondsLeft: 0) - 0.35) <= 1e-6)
    }

    @Test func fadeStaysInRangeOutsideTheMinute() {
        #expect(abs(BreakFade.saturation(secondsLeft: 90) - 1) <= 1e-6)
        #expect(abs(BreakFade.saturation(secondsLeft: -5) - 0.25) <= 1e-6)
        #expect(abs(BreakFade.voiceAlpha(secondsLeft: -1) - 0.35) <= 1e-6)
    }

    @Test func countdownIsSixtySecondsOfWholeSteps() {
        #expect(breakCountdownSeconds == 60)
        let t0 = 1_000_000
        #expect(BreakCountdown.secondsLeft(startedAtMs: t0, nowMs: t0) == 60)
        #expect(BreakCountdown.secondsLeft(startedAtMs: t0, nowMs: t0 + 999) == 60)
        #expect(BreakCountdown.secondsLeft(startedAtMs: t0, nowMs: t0 + 1_000) == 59)
        #expect(BreakCountdown.secondsLeft(startedAtMs: t0, nowMs: t0 + 30_500) == 30)
        #expect(BreakCountdown.secondsLeft(startedAtMs: t0, nowMs: t0 + 59_999) == 1)
        #expect(BreakCountdown.secondsLeft(startedAtMs: t0, nowMs: t0 + 60_000) == 0)
        #expect(BreakCountdown.secondsLeft(startedAtMs: t0, nowMs: t0 + 3_600_000) == 0)
        // A clock that went backwards never adds time.
        #expect(BreakCountdown.secondsLeft(startedAtMs: t0, nowMs: t0 - 5_000) == 60)
    }

    @Test func nextTickLandsOnTheSecond() {
        #expect(BreakCountdown.untilNextTickMs(startedAtMs: 0, nowMs: 0) == 1_000)
        #expect(BreakCountdown.untilNextTickMs(startedAtMs: 0, nowMs: 10_750) == 250)
        #expect(BreakCountdown.secondsWaited(startedAtMs: 0, nowMs: 12_999) == 12)
    }

    @Test func labelsChangeAtZero() {
        #expect(BreakCopy.clockLabel(1) == "You can unlock in")
        #expect(BreakCopy.clockLabel(0) == "You can unlock now")
        #expect(BreakCopy.unlockLabel(secondsLeft: 60, minutes: 30) == "Unlock anyway (60s)")
        #expect(BreakCopy.unlockLabel(secondsLeft: 1, minutes: 30) == "Unlock anyway (1s)")
        #expect(BreakCopy.unlockLabel(secondsLeft: 0, minutes: 30) == "Unlock for 30 min")
        #expect(BreakCopy.unlockLabel(secondsLeft: 0, minutes: 15) == "Unlock for 15 min")
    }

    @Test func gapsTheDesignDoesNotDraw() {
        // Sprig at the floor level cannot drop one; no streak, no streak row (DECISIONS.md, #128).
        guard case .normal(let rows) = BreakCosts.of(level: LevelRules.floor, streakDays: 0, breaksLeft: 3, overCap: false) else {
            Issue.record("expected BreakCosts.normal")
            return
        }
        #expect(rows.map(\.text) == ["Sprig wilts until tomorrow.", "2 of 3 breaks left this week."])
        guard case .lastResort(_, let line) = BreakCosts.of(level: 1, streakDays: 0, breaksLeft: 0, overCap: true) else {
            Issue.record("expected BreakCosts.lastResort")
            return
        }
        #expect(line == "Today is written off. It won't count toward your streak, and your shield can't save it.")
    }

    @Test func designArtboardGivesTheDesignValues() {
        // 390 × 844, the design's headline (2 lines of 38 → ends at 136) and bubble (41 tall).
        let s = BreakSprig.spot(widthDp: 390, heightDp: 844, textBottomDp: 136, bubbleHeightDp: 41)
        #expect(s.crestDp == 312)
        #expect(s.sprigDp == 230)
        #expect(s.sprigTopDp == 116)
        #expect(s.sprigLeftDp == 166)
        #expect(s.bubbleTopDp == 178)
    }

    @Test func narrowScreenShrinksSprigAndKeepsTheHeadlineColumn() {
        let s = BreakSprig.spot(widthDp: 360, heightDp: 915, textBottomDp: 136, bubbleHeightDp: 41)
        #expect(s.crestDp == 312)
        #expect(s.sprigDp == 200)
        #expect(s.sprigLeftDp == 166)
        #expect(s.sprigTopDp + s.sprigDp == 312 + 34, "bottom stays 34 below the crest")
        let wide = BreakSprig.spot(widthDp: 412, heightDp: 915, textBottomDp: 136, bubbleHeightDp: 41)
        #expect(wide.sprigDp == 230)
        #expect(wide.sprigLeftDp == 412 + 6 - 230)
    }

    @Test func shortScreenBringsTheCrestUpAndSprigShrinksWithIt() {
        let s = BreakSprig.spot(widthDp: 360, heightDp: 640, textBottomDp: 136, bubbleHeightDp: 41)
        #expect(s.crestDp == BreakSprig.crestMinDp)
        #expect(s.sprigDp == BreakSprig.sizeMinDp)
        #expect(s.sprigTopDp + s.sprigDp == s.crestDp + 34)
        #expect(s.bubbleTopDp >= 136 + 12, "bubble clears the headline")
        #expect(s.bubbleTopDp + 41 <= s.crestDp, "bubble ends above the crest")
    }
}
