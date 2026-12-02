// Port of feature/recap/RecapRules.kt.

import KeptCore
import KeptData

public enum RecapRules {
    /// Whether `record`'s day is the one that reset the streak (issue #16). `day_records` does not
    /// store the engine's `streakReset` flag, and adding it would mean a migration for one line of
    /// copy, so it is derived instead: the day did not count, did not spend the shield, ended at 0,
    /// and the day before ended above 0. A day that slipped when the streak was already 0 is a
    /// fresh start, not a reset, so the recap must not claim one.
    public static func streakReset(record: DayRecordEntity?, previous: DayRecordEntity?) -> Bool {
        guard let record, let previous else { return false }
        return !record.countedForStreak && !record.shieldConsumed && record.streakEnd == 0 && previous.streakEnd > 0
    }

    /// The recap outcome for a day record (`RecapOutcome.of`).
    public static func outcome(_ r: DayRecordEntity) -> RecapOutcome {
        RecapOutcome.of(
            counted: r.countedForStreak, unprotected: r.unprotected, writtenOff: r.writtenOff, shieldConsumed: r.shieldConsumed,
            habitsDone: r.habitsDone, habitsTotal: r.habitsTotal, weeklyMissed: r.weeklyDone < r.weeklyDue
        )
    }

    /// The weekly goals to name for `r`'s day (story #176): the ones whose must-do session was not
    /// logged in time, when that is why the day slipped or needed the shield. A day the lock was
    /// off, or one written off, has its own reason and names none.
    public static func weeklyMissed(_ r: DayRecordEntity) -> [String] {
        switch outcome(r) {
        case .slipped, .shield: WeeklyMissedCopy.read(r.weeklyMissed)
        default: []
        }
    }
}
