// Port of core/data/DebugSeeder.kt.

internal import GRDB
import KeptCore

/// Debug-only. Populates 12 days of history, two habits and a partially complete today so every
/// screen has something to show. Never runs in release builds.
public struct DebugSeeder: Sendable {
    private let database: KeptDatabase
    private let sprig: SprigRepository
    private let time: TimeSource

    public init(habitDao: HabitDao, entryDao: HabitEntryDao, dayDao: DayRecordDao, sprig: SprigRepository, prefs: KeptPreferences, time: TimeSource) {
        database = .shared(prefs.database, habitDao.database, entryDao.database, dayDao.database, sprig.database)
        self.sprig = sprig
        self.time = time
    }

    public func seedIfNeeded() async throws {
        try await database.write { db in
            let settings = try KeptPreferences.currentSettings(db)
            if settings.seeded { return }
            let today = time.today()
            let now = time.nowMillis()

            let exercise = try HabitDao.insert(db, HabitEntity(title: "Exercise", iconKey: "run", proofType: .manual, targetValue: 30, unit: "min", sortOrder: 0, createdAt: now))
            let read = try HabitDao.insert(db, HabitEntity(title: "Read", iconKey: "book", proofType: .manual, targetValue: 10, unit: "pages", sortOrder: 1, createdAt: now))

            // 13 finished days, one shielded miss on day 5, so the streak reads 12.
            var streak = 0
            var level = 1
            for i in stride(from: 13, through: 1, by: -1) {
                let date = today.minusDays(i)
                let missed = i == 5
                let done = missed ? 1 : 2
                if !missed {
                    streak += 1
                    level += 1
                }
                let key = date.description
                _ = try HabitEntryDao.upsert(
                    db,
                    HabitEntryEntity(habitId: exercise, date: key, progressValue: 30, completedAt: time.instantAt(date: date, minuteOfDay: 8 * 60 + 12).toEpochMilli())
                )
                _ = try HabitEntryDao.upsert(
                    db,
                    HabitEntryEntity(
                        habitId: read, date: key, progressValue: missed ? 0 : 10,
                        completedAt: missed ? nil : time.instantAt(date: date, minuteOfDay: 20 * 60 + 5).toEpochMilli()
                    )
                )
                try DayRecordDao.upsert(
                    db,
                    DayRecordEntity(
                        date: key, habitsDone: done, habitsTotal: 2,
                        breaksUsed: 0,
                        unprotected: false, broken: false, writtenOff: false,
                        countedForStreak: !missed, shieldConsumed: missed,
                        levelEnd: level, formId: SprigForm.forStreak(streak).id, streakEnd: streak, finalized: true
                    )
                )
                // Gallery unlocks as thresholds were crossed.
                if !missed && SprigForm.allCases.contains(where: { $0.streakThreshold == streak && streak > 0 }) {
                    let form = SprigForm.forStreak(streak)
                    try sprig.insertUnlock(db, form: form, date: date, streak: streak, seen: true)
                }
            }
            // Base form is always in the gallery.
            try sprig.insertUnlock(db, form: .sprig, date: today.minusDays(13), streak: 0, seen: true)

            // Today: neither habit done yet (both are manual tap-to-complete).
            try DayRecordDao.upsert(db, DayRecordEntity(date: today.description, habitsDone: 0, habitsTotal: 2))

            let seededStreak = streak
            let seededLevel = level
            try KeptPreferences.updateSprig(db) { _ in
                SprigState(
                    level: seededLevel, streakDays: seededStreak, bestStreak: seededStreak,
                    shieldAvailable: true, shieldWeekKey: StreakRules.weekKey(today),
                    lastRolloverDate: today.minusDays(1), wilted: false
                )
            }
            try KeptPreferences.updateSettings(db) { stored in
                var seeded = stored
                seeded.seeded = true
                seeded.onboardingDone = true
                seeded.firstUseDate = today.minusDays(13)
                return seeded
            }
        }
    }
}
