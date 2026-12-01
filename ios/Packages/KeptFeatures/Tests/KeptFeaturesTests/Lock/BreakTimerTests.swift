import KeptCore
import Testing
@testable import KeptFeatures

/// The break countdown lives in the view model (`BreakTimer`), not the view, so the app going
/// away keeps the break screen and its minute (issue #128). Time here is `TestBreakClock`'s,
/// standing in for the clock that counts from the phone's start.
@MainActor
struct BreakTimerTests {
    private let clock = TestBreakClock()

    @Test func aRebuiltTimerCarriesOnFromTheSavedStart() async {
        let saved = MemoryBreakTimerStore()
        let first = clock.timer(saved)
        first.start()
        first.markIntroPlayed()
        await clock.advance(12_500)
        #expect(first.secondsLeft == 48)

        // The app was closed: a new view model restores the same saved state, a little later.
        await clock.advance(3_000)
        let second = clock.timer(saved)
        #expect(second.breaking)
        #expect(second.secondsLeft == 45)
        #expect(second.introPlayed, "the rise is not replayed")
        await clock.advance(45_000)
        #expect(second.secondsLeft == 0)
    }

    @Test func startingAgainWhileOpenKeepsTheMinute() async {
        let t = clock.timer(MemoryBreakTimerStore())
        t.start()
        await clock.advance(20_500)
        #expect(!t.start())
        #expect(t.secondsLeft == 40)
    }

    @Test func cancelEndsTheBreakAndTheNextOneStartsFull() async {
        let saved = MemoryBreakTimerStore()
        let t = clock.timer(saved)
        t.start()
        t.markIntroPlayed()
        await clock.advance(30_500)
        t.cancel()
        #expect(!t.breaking)
        #expect(t.secondsLeft == 60)
        #expect(!clock.timer(saved).breaking)
        await clock.advance(5_000)
        #expect(t.secondsLeft == 60, "a cancelled countdown stops")

        t.start()
        await clock.settle()
        #expect(t.secondsLeft == 60)
        #expect(!t.introPlayed, "a new break plays the rise again")
    }

    // What follows is not in `BreakTimerTest.kt`: on Android the saved state does not outlive a
    // restart of the phone, and the clock there cannot be asked about one.

    @Test func theCountdownStepsOnceASecondAndStopsAtZero() async {
        let t = clock.timer(MemoryBreakTimerStore())
        t.start()
        var seen: [Int] = []
        for _ in 0..<62 {
            await clock.advance(1_000)
            seen.append(t.secondsLeft)
        }
        #expect(Array(seen.prefix(3)) == [59, 58, 57])
        #expect(Array(seen.suffix(3)) == [0, 0, 0])
        #expect(t.secondsWaited() == 62)
    }

    @Test func changingThePhonesTimeDoesNotShortenTheMinute() async {
        let saved = MemoryBreakTimerStore()
        let t = clock.timer(saved)
        t.start()
        await clock.advance(10_000)
        // The date is set a day ahead, then a day back: the countdown reads neither.
        clock.wall += 86_400_000
        await clock.advance(5_000)
        #expect(t.secondsLeft == 45)
        #expect(clock.timer(saved).secondsLeft == 45)
        clock.wall -= 2 * 86_400_000
        await clock.advance(5_000)
        #expect(t.secondsLeft == 40)
        #expect(clock.timer(saved).secondsLeft == 40)
    }

    @Test func aRestartOfThePhoneCountsTheTimeItTook() async {
        let saved = MemoryBreakTimerStore()
        let before = clock.timer(saved)
        before.start()
        await clock.advance(10_000)
        // Twenty seconds later the phone is back, ninety seconds after it started again.
        clock.restart(uptime: 90_000, away: 20_000)
        let after = clock.timer(saved)
        #expect(after.breaking)
        #expect(after.secondsLeft == 30)
        await clock.advance(30_000)
        #expect(after.secondsLeft == 0)
        #expect(after.secondsWaited() == 60)
        // From here the countdown is on the new clock: the date no longer matters.
        clock.wall -= 86_400_000
        #expect(clock.timer(saved).secondsLeft == 0)
    }

    @Test func aRestartWithTheDateSetBackStartsAFullMinuteNotMore() async {
        let saved = MemoryBreakTimerStore()
        clock.timer(saved).start()
        await clock.advance(10_000)
        clock.restart(uptime: 30_000, away: 40_000, wallShift: -3_600_000)
        let after = clock.timer(saved)
        #expect(after.secondsLeft == 60)
        await clock.advance(60_000)
        #expect(after.secondsLeft == 0)
    }

    @Test func aRestartThatCannotBeToldNeverCountsMoreThanPassed() async {
        // The break began 40 seconds after the phone started; it restarts and has been on for 50.
        let early = TestBreakClock(now: 40_000)
        let saved = MemoryBreakTimerStore()
        early.timer(saved).start()
        early.restart(uptime: 50_000, away: 120_000)
        let after = early.timer(saved)
        #expect(after.secondsLeft == 50, "ten seconds counted of the two minutes that passed")
    }

    @Test func theSystemClockOnlyMovesForward() {
        let a = BreakTimer.elapsedRealtime()
        let b = BreakTimer.elapsedRealtime()
        #expect(a > 0 && b >= a)
    }
}
