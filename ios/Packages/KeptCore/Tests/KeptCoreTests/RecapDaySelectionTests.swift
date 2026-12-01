import Testing
@testable import KeptCore

/// Port of `RecapDaySelectionTest.kt`. `RolloverEngine.recapDayFor` picks which day of a multi-day
/// catch-up the recap shows (issue #16).
struct RecapDaySelectionTests {
    private func output(_ date: LocalDate, reset: Bool = false, shield: Bool = false) -> RolloverEngine.Output {
        let summary = RolloverEngine.DaySummary(
            date: date, habitsDone: 0, habitsTotal: 2, lockedMillis: 0, breaksUsed: 0,
            unprotected: false, hollow: false, broken: false, writtenOff: false,
            countedForStreak: false, shieldConsumed: shield, streakReset: reset,
            levelEnd: 1, formEnd: .sprig, streakEnd: 0
        )
        return RolloverEngine.Output(state: SprigState(), summary: summary, unlocks: [], formBefore: .sprig, formAfter: .sprig)
    }

    private let d1 = LocalDate.of(2026, 9, 13)
    private var d2: LocalDate { d1.plusDays(1) }
    private var d3: LocalDate { d1.plusDays(2) }

    @Test func aSingleDayIsShownAsIs() {
        #expect(RolloverEngine.recapDayFor([output(d1, reset: true)]).summary.date == d1)
    }

    @Test func aGapShowsTheDayTheStreakResetNotTheLastDay() {
        let outputs = [output(d1, reset: true), output(d2), output(d3)]
        #expect(RolloverEngine.recapDayFor(outputs).summary.date == d1)
    }

    @Test func aGapShowsTheShieldedDayBeforeTheResetThatFollowedIt() {
        let outputs = [output(d1, shield: true), output(d2, reset: true), output(d3)]
        #expect(RolloverEngine.recapDayFor(outputs).summary.date == d1)
    }

    @Test func aGapWithNoResetOrShieldShowsTheLastDay() {
        let outputs = [output(d1), output(d2), output(d3)]
        #expect(RolloverEngine.recapDayFor(outputs).summary.date == d3)
    }
}
