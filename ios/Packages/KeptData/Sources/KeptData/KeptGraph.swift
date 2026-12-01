// Port of core/di/AppModule.kt: how the data layer is put together.

import KeptCore

/// Every repository and use-case over one store, built once per process. Android assembles the
/// same objects with Hilt; here the app, an extension or a test builds a `KeptGraph` and hands
/// its members to whoever needs them.
///
/// `HabitActions` and `RolloverRunner` serialize their own work, so a process must use one of
/// each: the ones here.
public struct KeptGraph: Sendable {
    public let database: KeptDatabase
    public let time: TimeSource
    public let prefs: KeptPreferences
    public let habits: HabitRepository
    public let days: DayRepository
    public let weeklyGoals: WeeklyGoalRepository
    public let sprig: SprigRepository
    public let lock: LockRepository
    public let promises: PromiseRepository
    public let actions: HabitActions
    public let rollover: RolloverRunner
    public let seeder: DebugSeeder

    /// `analytics`, `dayCompletion` and `recap` are the seams the app fills in; the defaults do
    /// nothing, which is what a test, a preview or an extension without them wants.
    public init(
        database: KeptDatabase,
        time: TimeSource = .system,
        analytics: any DataAnalytics = NoDataAnalytics(),
        dayCompletion: any DayCompletionReactor = NoDayCompletion(),
        recap: any RecapNotifier = NoRecap()
    ) {
        self.database = database
        self.time = time
        let prefs = KeptPreferences(database: database)
        let habits = HabitRepository(
            habitDao: database.habitDao(), entryDao: database.habitEntryDao(), dayDao: database.dayRecordDao(),
            prefs: prefs, time: time
        )
        let weeklyGoals = WeeklyGoalRepository(goalDao: database.weeklyGoalDao(), entryDao: database.weeklyGoalEntryDao(), time: time)
        let sprig = SprigRepository(prefs: prefs, galleryDao: database.galleryDao(), dayDao: database.dayRecordDao(), time: time)
        self.prefs = prefs
        self.habits = habits
        self.weeklyGoals = weeklyGoals
        self.sprig = sprig
        days = DayRepository(dayDao: database.dayRecordDao(), time: time)
        lock = LockRepository(
            breakDao: database.lockBreakDao(), gapDao: database.protectionGapDao(), dayDao: database.dayRecordDao(),
            prefs: prefs, habits: habits, sprig: sprig, time: time, weeklyGoals: weeklyGoals
        )
        promises = PromiseRepository(dao: database.promiseDao(), habits: habits, time: time)
        actions = HabitActions(
            habits: habits, sprig: sprig, prefs: prefs, time: time, analytics: analytics,
            dayCompletion: dayCompletion, weeklyGoals: weeklyGoals
        )
        rollover = RolloverRunner(
            prefs: prefs, habitDao: database.habitDao(), entryDao: database.habitEntryDao(), dayDao: database.dayRecordDao(),
            breakDao: database.lockBreakDao(), gapDao: database.protectionGapDao(), sprig: sprig, habits: habits, time: time,
            recap: recap, analytics: analytics, weeklyGoalDao: database.weeklyGoalDao(), weeklyEntryDao: database.weeklyGoalEntryDao()
        )
        seeder = DebugSeeder(
            habitDao: database.habitDao(), entryDao: database.habitEntryDao(), dayDao: database.dayRecordDao(),
            sprig: sprig, prefs: prefs, time: time
        )
    }
}

/// Does nothing about a finished day.
public struct NoDayCompletion: DayCompletionReactor {
    public init() {}
    public func onDayCompleted() async throws {}
}

/// Shows no recap.
public struct NoRecap: RecapNotifier {
    public init() {}
    public func showRecap(summary: RolloverEngine.DaySummary, unlocks: [RolloverEngine.Unlock]) async {}
}
