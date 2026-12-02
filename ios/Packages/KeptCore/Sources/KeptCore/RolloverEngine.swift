// Port of core/domain/RolloverEngine.kt.

/// Applies end-of-day rules for one calendar day. Called once per day that has passed, in order,
/// so a phone that was off for three days catches up deterministically.
public enum RolloverEngine {
    public struct DayInput: Equatable, Sendable {
        public var date: LocalDate
        /// Habits ticked at any point that day, late ones included. Recorded, but not what counts.
        public var habitsDone: Int
        /// Habits ticked before that day's give-up time (issue #7). Only these count: the copy has
        /// always said a day is missed once the give-up time passes, so the rollover enforces it.
        public var habitsDoneBeforeDue: Int
        public var habitsTotal: Int
        public var lockedMillis: Int
        public var breaksUsed: Int
        public var writtenOff: Bool
        public var unprotected: Bool
        /// Weekly goals whose must-do day this was (issue #165, story #176), worked out for this
        /// date by `WeeklyDay.outcome`. 0 on a day no goal made a must-do day, and with no goal.
        public var weeklyDue: Int
        /// Of those, the sessions logged before that day's give-up time. Only these count.
        public var weeklyDoneBeforeDue: Int
        /// The names of the goals whose must-do session was not logged in time, for the recap.
        public var weeklyMissed: [String]

        public init(
            date: LocalDate,
            habitsDone: Int,
            habitsDoneBeforeDue: Int,
            habitsTotal: Int,
            lockedMillis: Int,
            breaksUsed: Int,
            writtenOff: Bool,
            unprotected: Bool,
            weeklyDue: Int = 0,
            weeklyDoneBeforeDue: Int = 0,
            weeklyMissed: [String] = []
        ) {
            self.date = date
            self.habitsDone = habitsDone
            self.habitsDoneBeforeDue = habitsDoneBeforeDue
            self.habitsTotal = habitsTotal
            self.lockedMillis = lockedMillis
            self.breaksUsed = breaksUsed
            self.writtenOff = writtenOff
            self.unprotected = unprotected
            self.weeklyDue = weeklyDue
            self.weeklyDoneBeforeDue = weeklyDoneBeforeDue
            self.weeklyMissed = weeklyMissed
        }

        /// The day's promise: every habit, and on a must-do day every must-do session, before the
        /// give-up time. A day with no habits never counts, with or without a weekly session.
        public var allDone: Bool {
            habitsTotal > 0 && habitsDoneBeforeDue >= habitsTotal && weeklyDoneBeforeDue >= weeklyDue
        }
    }

    public struct DaySummary: Equatable, Sendable {
        public var date: LocalDate
        public var habitsDone: Int
        public var habitsTotal: Int
        public var lockedMillis: Int
        public var breaksUsed: Int
        public var unprotected: Bool
        /// Unprotected and not written off: shown hollow, costs nothing (issue #2).
        public var hollow: Bool
        public var broken: Bool
        public var writtenOff: Bool
        public var countedForStreak: Bool
        public var shieldConsumed: Bool
        public var streakReset: Bool
        public var levelEnd: Int
        public var formEnd: SprigForm
        public var streakEnd: Int
        public var weeklyDue: Int
        /// Must-do sessions logged before the give-up time.
        public var weeklyDone: Int
        public var weeklyMissed: [String]

        public init(
            date: LocalDate,
            habitsDone: Int,
            habitsTotal: Int,
            lockedMillis: Int,
            breaksUsed: Int,
            unprotected: Bool,
            hollow: Bool,
            broken: Bool,
            writtenOff: Bool,
            countedForStreak: Bool,
            shieldConsumed: Bool,
            streakReset: Bool,
            levelEnd: Int,
            formEnd: SprigForm,
            streakEnd: Int,
            weeklyDue: Int = 0,
            weeklyDone: Int = 0,
            weeklyMissed: [String] = []
        ) {
            self.date = date
            self.habitsDone = habitsDone
            self.habitsTotal = habitsTotal
            self.lockedMillis = lockedMillis
            self.breaksUsed = breaksUsed
            self.unprotected = unprotected
            self.hollow = hollow
            self.broken = broken
            self.writtenOff = writtenOff
            self.countedForStreak = countedForStreak
            self.shieldConsumed = shieldConsumed
            self.streakReset = streakReset
            self.levelEnd = levelEnd
            self.formEnd = formEnd
            self.streakEnd = streakEnd
            self.weeklyDue = weeklyDue
            self.weeklyDone = weeklyDone
            self.weeklyMissed = weeklyMissed
        }
    }

    public struct Unlock: Equatable, Sendable {
        public var form: SprigForm
        public var date: LocalDate
        public var streakAtUnlock: Int

        public init(form: SprigForm, date: LocalDate, streakAtUnlock: Int) {
            self.form = form
            self.date = date
            self.streakAtUnlock = streakAtUnlock
        }
    }

    public struct Output: Equatable, Sendable {
        public var state: SprigState
        public var summary: DaySummary
        public var unlocks: [Unlock]
        public var formBefore: SprigForm
        public var formAfter: SprigForm

        public init(state: SprigState, summary: DaySummary, unlocks: [Unlock], formBefore: SprigForm, formAfter: SprigForm) {
            self.state = state
            self.summary = summary
            self.unlocks = unlocks
            self.formBefore = formBefore
            self.formAfter = formAfter
        }
    }

    public static func rollover(state: SprigState, input: DayInput) -> Output {
        let refilled = StreakRules.refillShield(state: state, today: input.date)
        let formBefore = refilled.form
        let outcome = StreakRules.DayOutcome(
            allHabitsDone: input.allDone,
            unprotected: input.unprotected,
            writtenOff: input.writtenOff
        )
        let streakResult = StreakRules.apply(streak: refilled.streakDays, shieldAvailable: refilled.shieldAvailable, outcome: outcome)

        var unlocks: [Unlock] = []
        let formAfter = SprigForm.forStreak(streakResult.streak)
        if streakResult.counted {
            // Any form whose threshold is crossed exactly today is a fresh unlock.
            for form in SprigForm.allCases where form.streakThreshold == streakResult.streak && form.streakThreshold > 0 {
                unlocks.append(Unlock(form: form, date: input.date, streakAtUnlock: streakResult.streak))
            }
        }

        var newState = refilled
        newState.streakDays = streakResult.streak
        newState.bestStreak = max(refilled.bestStreak, refilled.streakDays, streakResult.streak)
        newState.shieldAvailable = streakResult.shieldAvailable
        newState.lastRolloverDate = input.date
        // A completed day heals a wilt; anything else keeps it.
        newState.wilted = streakResult.counted ? false : refilled.wilted

        let summary = DaySummary(
            date: input.date,
            habitsDone: input.habitsDone,
            habitsTotal: input.habitsTotal,
            lockedMillis: input.lockedMillis,
            breaksUsed: input.breaksUsed,
            unprotected: input.unprotected,
            hollow: streakResult.hollow,
            broken: input.breaksUsed > 0,
            writtenOff: input.writtenOff,
            countedForStreak: streakResult.counted,
            shieldConsumed: streakResult.shieldConsumed,
            streakReset: streakResult.reset,
            levelEnd: newState.level,
            formEnd: formAfter,
            streakEnd: streakResult.streak,
            weeklyDue: input.weeklyDue,
            weeklyDone: input.weeklyDoneBeforeDue,
            weeklyMissed: input.weeklyMissed
        )
        return Output(state: newState, summary: summary, unlocks: unlocks, formBefore: formBefore, formAfter: formAfter)
    }

    /// Which of a run's outputs the recap should show (issue #16). After a gap of several days the
    /// teen sees one recap, and the day that matters is the one where something happened to the
    /// streak: the first day that consumed the shield or reset the streak. Showing the last day
    /// instead reported a slipped day that was already at 0 as if it were the one that cost the
    /// streak. When no day did either, the most recent day is as good a summary as any.
    public static func recapDayFor(_ outputs: [Output]) -> Output {
        precondition(!outputs.isEmpty, "no outputs to pick a recap day from")
        return outputs.first { $0.summary.streakReset || $0.summary.shieldConsumed } ?? outputs[outputs.count - 1]
    }

    /// Dates that still need a rollover: from the day after the last rollover up to and including `yesterday`.
    public static func pendingDates(lastRolloverDate: LocalDate?, yesterday: LocalDate, firstUseDate: LocalDate) -> [LocalDate] {
        let start = lastRolloverDate?.plusDays(1) ?? firstUseDate
        if start.isAfter(yesterday) { return [] }
        var out: [LocalDate] = []
        var d = start
        // Guard against pathological clock jumps.
        var count = 0
        while !d.isAfter(yesterday) && count < 400 {
            out.append(d)
            d = d.plusDays(1)
            count += 1
        }
        return out
    }
}
