import Foundation
import Testing
@testable import KeptCore

/// Port of `RolloverEngineTest.kt`.
struct RolloverEngineTests {
    private func day(
        _ date: LocalDate,
        done: Int = 2,
        beforeDue: Int? = nil,
        total: Int = 2,
        breaks: Int = 0,
        writtenOff: Bool = false,
        unprotected: Bool = false
    ) -> RolloverEngine.DayInput {
        RolloverEngine.DayInput(
            date: date, habitsDone: done, habitsDoneBeforeDue: beforeDue ?? done, habitsTotal: total, lockedMillis: 3 * 3_600_000,
            breaksUsed: breaks, writtenOff: writtenOff, unprotected: unprotected
        )
    }

    @Test func completingEveryHabitExtendsTheStreakAndRecordsTheDate() {
        let d = LocalDate.of(2026, 9, 5)
        let out = RolloverEngine.rollover(state: SprigState(streakDays: 6), input: day(d))
        #expect(out.state.streakDays == 7)
        #expect(out.state.lastRolloverDate == d)
        #expect(out.summary.countedForStreak)
    }

    @Test func crossingAThresholdUnlocksThatFormOnThatDate() {
        let d = LocalDate.of(2026, 9, 5)
        let out = RolloverEngine.rollover(state: SprigState(streakDays: 6), input: day(d))
        #expect(out.formBefore == .bud)
        #expect(out.formAfter == .bloom)
        #expect(out.unlocks.count == 1)
        #expect(out.unlocks[0].form == .bloom)
        #expect(out.unlocks[0].date == d)
        #expect(out.unlocks[0].streakAtUnlock == 7)
    }

    @Test func aMissedDayUsesTheShieldAndUnlocksNothing() {
        let d = LocalDate.of(2026, 9, 5)
        let state = SprigState(streakDays: 6, shieldAvailable: true, shieldWeekKey: StreakRules.weekKey(d))
        let out = RolloverEngine.rollover(state: state, input: day(d, done: 1))
        #expect(out.state.streakDays == 6)
        #expect(out.summary.shieldConsumed)
        #expect(!out.state.shieldAvailable)
        #expect(out.unlocks.isEmpty)
    }

    @Test func aMissedDayWithoutShieldDropsTheDisplayedForm() {
        let d = LocalDate.of(2026, 9, 5)
        let state = SprigState(streakDays: 10, shieldAvailable: false, shieldWeekKey: StreakRules.weekKey(d))
        let out = RolloverEngine.rollover(state: state, input: day(d, done: 0))
        #expect(out.state.streakDays == 0)
        #expect(out.formBefore == .bloom)
        #expect(out.formAfter == .sprig)
        #expect(out.summary.streakReset)
        #expect(out.state.bestStreak == 10)
    }

    @Test func rolloverOnAMondayRefillsTheShieldBeforeApplyingTheDay() {
        let monday = LocalDate.of(2026, 9, 7)
        let state = SprigState(streakDays: 3, shieldAvailable: false, shieldWeekKey: StreakRules.weekKey(monday.minusDays(1)))
        let out = RolloverEngine.rollover(state: state, input: day(monday, done: 0))
        // Shield refilled for the new week, then consumed by the miss.
        #expect(out.state.streakDays == 3)
        #expect(out.summary.shieldConsumed)
    }

    @Test func aBrokenDayStillCountsButIsMarked() {
        let d = LocalDate.of(2026, 9, 5)
        let out = RolloverEngine.rollover(state: SprigState(streakDays: 1, wilted: true), input: day(d, breaks: 1))
        #expect(out.state.streakDays == 2)
        #expect(out.summary.broken)
        #expect(!out.state.wilted)
    }

    @Test func anUnprotectedDayIsHollowRecordedNotCountedNothingLost() {
        // Issue #2: the lock stopping is the app's failure, not the teen's. The day is recorded so
        // the week strip can show it hollow, but the streak holds and the shield is untouched.
        let d = LocalDate.of(2026, 9, 5)
        let state = SprigState(streakDays: 9, shieldAvailable: true, shieldWeekKey: StreakRules.weekKey(d))
        let out = RolloverEngine.rollover(state: state, input: day(d, unprotected: true))
        #expect(out.state.streakDays == 9)
        #expect(out.state.shieldAvailable)
        #expect(!out.summary.shieldConsumed)
        #expect(!out.summary.streakReset)
        #expect(!out.summary.countedForStreak)
        #expect(out.summary.hollow)
        #expect(out.summary.unprotected)
        #expect(out.summary.habitsDone == 2)
        #expect(out.unlocks.isEmpty)
    }

    @Test func anUnprotectedDayWithNothingDoneStillHoldsTheStreak() {
        let d = LocalDate.of(2026, 9, 5)
        let state = SprigState(streakDays: 9, shieldAvailable: false, shieldWeekKey: StreakRules.weekKey(d))
        let out = RolloverEngine.rollover(state: state, input: day(d, done: 0, unprotected: true))
        #expect(out.state.streakDays == 9)
        #expect(!out.summary.streakReset)
        #expect(out.summary.hollow)
    }

    @Test func aHollowDayDoesNotHealAWilt() {
        let d = LocalDate.of(2026, 9, 5)
        let state = SprigState(streakDays: 4, wilted: true)
        let out = RolloverEngine.rollover(state: state, input: day(d, unprotected: true))
        #expect(out.state.wilted)
    }

    @Test func anUnprotectedDayThatBrokeTheCapIsStillWrittenOff() {
        let d = LocalDate.of(2026, 9, 5)
        let state = SprigState(streakDays: 5, shieldAvailable: false, shieldWeekKey: StreakRules.weekKey(d))
        let out = RolloverEngine.rollover(state: state, input: day(d, breaks: 4, writtenOff: true, unprotected: true))
        #expect(out.state.streakDays == 0)
        #expect(!out.summary.hollow)
        #expect(out.summary.writtenOff)
    }

    @Test func aWrittenOffDayDoesNotSpendTheShieldIssue143() {
        // The break screen said "your shield can't save it", so the engine must not spend it.
        let d = LocalDate.of(2026, 9, 5)
        let state = SprigState(streakDays: 8, shieldAvailable: true, shieldWeekKey: StreakRules.weekKey(d))
        let out = RolloverEngine.rollover(state: state, input: day(d, done: 1, breaks: 4, writtenOff: true))
        #expect(!out.summary.shieldConsumed)
        #expect(out.state.shieldAvailable)
        #expect(out.summary.writtenOff)
        #expect(out.summary.streakReset)
        #expect(out.state.streakDays == 0)
        #expect(out.state.bestStreak == 8)
        #expect(
            RecapOutcome.of(
                counted: out.summary.countedForStreak, unprotected: out.summary.unprotected, writtenOff: out.summary.writtenOff,
                shieldConsumed: out.summary.shieldConsumed, habitsDone: out.summary.habitsDone, habitsTotal: out.summary.habitsTotal
            ) == .writtenOff
        )
    }

    @Test func theUnspentShieldStillSavesALaterMissedDayThatWeekIssue143() {
        // Thursday written off, Friday kept, Saturday missed: the shield is still there for Saturday.
        let thu = LocalDate.of(2026, 9, 3)
        var state = SprigState(streakDays: 8, shieldAvailable: true, shieldWeekKey: StreakRules.weekKey(thu))
        state = RolloverEngine.rollover(state: state, input: day(thu, breaks: 4, writtenOff: true)).state
        state = RolloverEngine.rollover(state: state, input: day(thu.plusDays(1))).state
        #expect(state.streakDays == 1)
        let sat = RolloverEngine.rollover(state: state, input: day(thu.plusDays(2), done: 0))
        #expect(sat.summary.shieldConsumed)
        #expect(!sat.summary.streakReset)
        #expect(sat.state.streakDays == 1)
        #expect(!sat.state.shieldAvailable)
    }

    @Test func pendingDatesAcrossAMultiDayGapAreProcessedInOrder() {
        let last = LocalDate.of(2026, 9, 1)
        let yesterday = LocalDate.of(2026, 9, 4)
        let pending = RolloverEngine.pendingDates(lastRolloverDate: last, yesterday: yesterday, firstUseDate: LocalDate.of(2026, 8, 1))
        #expect(pending == [LocalDate.of(2026, 9, 2), LocalDate.of(2026, 9, 3), LocalDate.of(2026, 9, 4)])
    }

    @Test func noPendingDatesWhenRolloverAlreadyRanForYesterday() {
        let y = LocalDate.of(2026, 9, 4)
        #expect(RolloverEngine.pendingDates(lastRolloverDate: y, yesterday: y, firstUseDate: y.minusDays(10)).isEmpty)
    }

    @Test func firstUseDateBoundsTheCatchUpWhenNothingHasRolledOverYet() {
        let pending = RolloverEngine.pendingDates(
            lastRolloverDate: nil, yesterday: LocalDate.of(2026, 9, 4), firstUseDate: LocalDate.of(2026, 9, 3)
        )
        #expect(pending.count == 2)
    }

    @Test func aHabitTickedAfterTheGiveUpTimeDoesNotCountAndTheDayIsMissed() {
        let d = LocalDate.of(2026, 9, 5)
        let state = SprigState(streakDays: 4, shieldAvailable: false, shieldWeekKey: StreakRules.weekKey(d))
        // Both habits were ticked, but one of them after the give-up time.
        let out = RolloverEngine.rollover(state: state, input: day(d, done: 2, beforeDue: 1))
        #expect(!out.summary.countedForStreak)
        #expect(out.state.streakDays == 0)
        #expect(out.summary.streakReset)
        // The record still shows what was actually ticked.
        #expect(out.summary.habitsDone == 2)
    }

    @Test func aWrappingLockWindowKeepsADayTickedBeforeTheNextMorning() throws {
        // 22:00 -> 06:00. The same counting the runner does: a completion counts when it lands
        // before that day's give-up moment, which for a wrapping window is the next morning.
        let zone = try #require(TimeZone(identifier: "Europe/London"))
        let d = LocalDate.of(2026, 9, 5)
        let from = 22 * 60
        let due = 6 * 60
        let dueMillis = GiveUpTime.instantFor(date: d, lockFromMinute: from, dueMinute: due, zone: zone).toEpochMilli()
        func at(_ date: LocalDate, _ minute: Int) -> Int {
            date.atTime(minute / 60, minute % 60).toInstant(zone: zone).toEpochMilli()
        }

        let completions = [at(d, 23 * 60), at(d.plusDays(1), 2 * 60)]
        let beforeDue = completions.filter { $0 < dueMillis }.count
        #expect(beforeDue == 2)

        let out = RolloverEngine.rollover(
            state: SprigState(streakDays: 4),
            input: day(d, done: completions.count, beforeDue: beforeDue)
        )
        #expect(out.summary.countedForStreak)
        #expect(out.state.streakDays == 5)

        // The same ticks against a normal 07:00 -> 21:00 window are both too late.
        let normalDue = GiveUpTime.instantFor(date: d, lockFromMinute: 7 * 60, dueMinute: 21 * 60, zone: zone).toEpochMilli()
        #expect(completions.filter { $0 < normalDue }.count == 0)
    }

    @Test func consecutiveDaysAcrossAYearBoundaryEachExtendTheStreak() {
        // The engine works on calendar dates; the caller resolves the local date. Here we assert the
        // state after two consecutive days is two increments, independent of the wall clock.
        var state = SprigState()
        state = RolloverEngine.rollover(state: state, input: day(LocalDate.of(2026, 12, 31))).state
        state = RolloverEngine.rollover(state: state, input: day(LocalDate.of(2027, 1, 1))).state
        #expect(state.streakDays == 2)
        #expect(state.lastRolloverDate == LocalDate.of(2027, 1, 1))
    }

    // --- weekly goals: a must-do day's promise is the habits and the session (issue #165, story #176) ---

    /// Wednesday 25 November 2026, both habits ticked in time; `due` must-do sessions, `done` of them logged in time.
    private func mustDoDay(due: Int, done: Int, missed: [String] = [], habitsDone: Int = 2) -> RolloverEngine.DayInput {
        copy(day(wednesday, done: habitsDone)) {
            $0.weeklyDue = due
            $0.weeklyDoneBeforeDue = done
            $0.weeklyMissed = missed
        }
    }

    private let wednesday = LocalDate.of(2026, 11, 25)
    private func streakOf(_ n: Int, shield: Bool) -> SprigState {
        SprigState(streakDays: n, shieldAvailable: shield, shieldWeekKey: StreakRules.weekKey(wednesday))
    }

    @Test func habitsDoneAndTheMustDoSessionDoneCountsTheDay() {
        let out = RolloverEngine.rollover(state: streakOf(6, shield: false), input: mustDoDay(due: 1, done: 1))
        #expect(out.summary.countedForStreak)
        #expect(out.state.streakDays == 7)
        #expect(out.summary.weeklyDue == 1)
        #expect(out.summary.weeklyDone == 1)
        #expect(out.summary.weeklyMissed == [])
    }

    @Test func habitsDoneAndTheMustDoSessionMissedDoesNotCountAndResetsTheStreakWithNoShield() {
        let out = RolloverEngine.rollover(state: streakOf(6, shield: false), input: mustDoDay(due: 1, done: 0, missed: ["Exercise"]))
        #expect(!out.summary.countedForStreak)
        #expect(!out.summary.shieldConsumed)
        #expect(out.summary.streakReset)
        #expect(out.state.streakDays == 0)
        #expect(out.summary.habitsDone == 2)
        #expect(out.summary.weeklyDue == 1)
        #expect(out.summary.weeklyDone == 0)
        #expect(out.summary.weeklyMissed == ["Exercise"])
    }

    @Test func theShieldCoversAMissedMustDoSessionWhenOneIsAvailable() {
        let out = RolloverEngine.rollover(state: streakOf(6, shield: true), input: mustDoDay(due: 1, done: 0, missed: ["Exercise"]))
        #expect(!out.summary.countedForStreak)
        #expect(out.summary.shieldConsumed)
        #expect(!out.summary.streakReset)
        #expect(out.state.streakDays == 6)
        #expect(!out.state.shieldAvailable)
    }

    @Test func oneOfTwoMustDoSessionsIsNotEnough() {
        let out = RolloverEngine.rollover(state: streakOf(6, shield: false), input: mustDoDay(due: 2, done: 1, missed: ["Read"]))
        #expect(!out.summary.countedForStreak)
        #expect(out.state.streakDays == 0)
    }

    @Test func aDayThatIsNotAMustDoDayIgnoresWeeklyGoalsAndADayWithNoGoalIsUnchanged() {
        // No session was due: the default input, which is what a day with no weekly goal is too.
        let plain = RolloverEngine.rollover(state: streakOf(6, shield: false), input: day(wednesday))
        let notDue = RolloverEngine.rollover(state: streakOf(6, shield: false), input: mustDoDay(due: 0, done: 0))
        #expect(notDue == plain)
        #expect(plain.summary.countedForStreak)
        #expect(plain.state.streakDays == 7)
        #expect(plain.summary.weeklyDue == 0)
        // And the habits still decide such a day on their own.
        let slipped = RolloverEngine.rollover(state: streakOf(6, shield: false), input: mustDoDay(due: 0, done: 0, habitsDone: 1))
        #expect(!slipped.summary.countedForStreak)
    }

    @Test func aMustDoSessionDoesNotMakeUpForAHabitADayWithNoHabitsOrADayTheLockWasOff() {
        #expect(
            !RolloverEngine.rollover(state: streakOf(6, shield: false), input: mustDoDay(due: 1, done: 1, habitsDone: 1))
                .summary.countedForStreak
        )
        // No habits: the day never counted before weekly goals, and a session alone does not change that.
        let noHabits = copy(day(wednesday, done: 0, total: 0)) {
            $0.weeklyDue = 1
            $0.weeklyDoneBeforeDue = 1
        }
        #expect(!RolloverEngine.rollover(state: streakOf(6, shield: false), input: noHabits).summary.countedForStreak)
        // A day the lock was off stays hollow and free, whatever the session did.
        let off = RolloverEngine.rollover(
            state: streakOf(6, shield: true),
            input: copy(day(wednesday, unprotected: true)) {
                $0.weeklyDue = 1
                $0.weeklyDoneBeforeDue = 0
            }
        )
        #expect(off.summary.hollow)
        #expect(off.state.streakDays == 6)
        #expect(off.state.shieldAvailable)
    }
}
