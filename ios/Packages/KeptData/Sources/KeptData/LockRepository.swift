// Port of core/data/LockRepository.kt.

import Foundation
internal import GRDB
import KeptCore

/// The exceptions to the lock as iPhone holds them: `Settings.exceptionsSelection` and
/// `Settings.exceptionsCount` by themselves, for a screen that shows or edits only those. On
/// Android this is the list of `allowed_apps` rows.
public struct LockExceptions: Equatable, Sendable {
    public var selection: Data?
    public var count: Int

    public init(selection: Data? = nil, count: Int = 0) {
        self.selection = selection
        self.count = count
    }
}

/// Everything the enforcement layer and the UI need to know about the lock right now.
public struct LockState: Equatable, Sendable {
    public var settings: Settings
    public var today: TodaySummary
    public var breakActiveUntil: Instant?
    public var breaksUsedThisWeek: Int
    /// Android's per-app exceptions, by package name. Always empty on iPhone, where the exceptions
    /// are one opaque selection (`settings.exceptionsSelection`); kept so `snapshot` and the
    /// `LockPolicy` helpers read as they do on Android.
    public var userExceptions: Set<String>
    public var unprotectedToday: Bool
    /// The active weekly goals with this week's state (issue #165). Empty with no goal.
    public var weekly: [WeeklyGoalWeek]

    public init(
        settings: Settings,
        today: TodaySummary,
        breakActiveUntil: Instant?,
        breaksUsedThisWeek: Int,
        userExceptions: Set<String>,
        unprotectedToday: Bool,
        weekly: [WeeklyGoalWeek] = []
    ) {
        self.settings = settings
        self.today = today
        self.breakActiveUntil = breakActiveUntil
        self.breaksUsedThisWeek = breaksUsedThisWeek
        self.userExceptions = userExceptions
        self.unprotectedToday = unprotectedToday
        self.weekly = weekly
    }

    public var breaksRemaining: Int { max(0, BreakCap.maxPerRollingWeek - breaksUsedThisWeek) }
    public var nextBreakOverCap: Bool { breaksUsedThisWeek >= BreakCap.maxPerRollingWeek }

    /// The goals whose must-do session is not logged today, in the goals' order (issue #165).
    public var weeklyMustDo: [WeeklyGoalWeek] { weekly.filter(\.week.isMustDay) }

    /// Any active goal whose today is a must-do day with no session yet: it holds the daily lock.
    public var weeklyMustDoIncomplete: Bool { weekly.contains(where: \.week.isMustDay) }

    /// A habit is left today: the other thing that holds the daily lock.
    public var habitsIncomplete: Bool { !today.allDone && today.total > 0 }

    public func snapshot(hardAllowlist: Set<String>, launchable: Set<String>?) -> LockPolicy.Snapshot {
        LockPolicy.Snapshot(
            lockFromMinute: settings.lockFromMinute,
            dueMinute: settings.dueMinute,
            habitsIncomplete: habitsIncomplete,
            breakActiveUntil: breakActiveUntil,
            hardAllowlist: hardAllowlist,
            userExceptions: userExceptions,
            launchable: launchable,
            onboardingDone: settings.onboardingDone,
            nightEnabled: settings.nightLockEnabled,
            nightFromMinute: settings.nightFromMinute,
            nightUntilMinute: settings.nightUntilMinute,
            weeklyMustDoIncomplete: weeklyMustDoIncomplete
        )
    }

    /// True when a lock is in force right now: the daily lock (window open, a habit or a weekly
    /// goal's must-do session still undone) or night lockdown (issue #164), and no active break.
    /// Used to gate the "are you sure" confirmation on lock-affecting settings changes
    /// (issue #1): which app is in front is irrelevant here, so `hardAllowlist` and
    /// `launchable` play no part in `LockPolicy.isLockActive` and are passed empty/nil.
    public func isLockActiveNow(now: Instant, localTime: LocalTime) -> Bool {
        LockPolicy.isLockActive(now: now, localTime: localTime, s: snapshot(hardAllowlist: [], launchable: nil))
    }

    /// The daily lock alone: habits and must-do sessions. A change to the lock window, the habits
    /// or a weekly goal can only open apps early while this one holds; during night lockdown alone
    /// it opens nothing (issue #164).
    public func isDailyLockActiveNow(now: Instant, localTime: LocalTime) -> Bool {
        LockPolicy.isDailyLockActive(now: now, localTime: localTime, s: snapshot(hardAllowlist: [], launchable: nil))
    }

    /// Night lockdown alone: what the Night lockdown group's own confirm asks about.
    public func isNightLockActiveNow(now: Instant, localTime: LocalTime) -> Bool {
        LockPolicy.isNightLockActive(now: now, localTime: localTime, s: snapshot(hardAllowlist: [], launchable: nil))
    }
}

public struct LockRepository: Sendable {
    private let database: KeptDatabase
    private let habits: HabitRepository
    private let sprig: SprigRepository
    private let time: TimeSource
    private let weeklyGoals: WeeklyGoalRepository

    /// Android's first parameter, the `allowed_apps` data access object, has no counterpart here.
    public init(
        breakDao: LockBreakDao,
        gapDao: ProtectionGapDao,
        dayDao: DayRecordDao,
        prefs: KeptPreferences,
        habits: HabitRepository,
        sprig: SprigRepository,
        time: TimeSource,
        weeklyGoals: WeeklyGoalRepository
    ) {
        database = .shared(breakDao.database, gapDao.database, dayDao.database, prefs.database, habits.database, sprig.database, weeklyGoals.database)
        self.habits = habits
        self.sprig = sprig
        self.time = time
        self.weeklyGoals = weeklyGoals
    }

    /// The exceptions to the lock: one encoded selection and its size, where Android lists apps.
    public func observeExceptions() -> AsyncStream<LockExceptions> {
        database.observe { db in
            let settings = try KeptPreferences.currentSettings(db)
            return LockExceptions(selection: settings.exceptionsSelection, count: settings.exceptionsCount)
        }
    }

    /// Replaces the exceptions with what the picker returned: the encoded selection (nil for
    /// none) and how many things it names. Stands in for Android's `addException` and
    /// `removeException`, which work one app at a time.
    public func setExceptions(selection: Data?, count: Int) async throws {
        try await database.write { db in
            try KeptPreferences.updateSettings(db) { stored in
                var changed = stored
                changed.exceptionsSelection = selection
                changed.exceptionsCount = count
                return changed
            }
        }
    }

    public func observeBreaksThisWeek() -> AsyncStream<[LockBreakEntity]> {
        time.ticker(60_000).flatMapLatest { now in
            database.observe { try LockBreakDao.since($0, now - BreakCap.windowMillis) }
        }.removeDuplicates()
    }

    /// Emits again when a setting, a habit, a tick, a break or a gap changes, when a session is
    /// logged or undone or a goal is edited or removed, on a new day, and at least once a minute,
    /// so the lock follows a weekly goal as it follows a habit (issue #165) and a break that has
    /// run out stops counting as active.
    public func observeState() -> AsyncStream<LockState> {
        // As on Android, the gaps looked at are those of the day this stream was started on.
        let gapDate = time.todayKey()
        return combineLatest(time.observeToday(), time.ticker(60_000)).flatMapLatest { clock in
            let (today, tick) = clock
            return database.observe { try state($0, today: today, weekSince: tick - BreakCap.windowMillis, gapDate: gapDate) }
        }.removeDuplicates()
    }

    public func currentState() async throws -> LockState {
        try await database.read { db in
            try state(db, today: time.today(), weekSince: time.nowMillis() - BreakCap.windowMillis, gapDate: time.todayKey())
        }
    }

    /// Records a break: unlocks apps for the configured duration, costs a level, wilts Sprig.
    public func breakLock() async throws -> LockBreakEntity {
        try await database.write { db in
            let now = time.now()
            let settings = try KeptPreferences.currentSettings(db)
            let recent = try LockBreakDao.since(db, now.toEpochMilli() - BreakCap.windowMillis).map { Instant.ofEpochMilli($0.timestamp) }
            let overCap = BreakCap.nextBreakIsOverCap(breakTimes: recent, now: now)
            let until = now.plusSeconds(settings.breakDurationMin * 60)
            let date = time.todayKey()
            let entity = LockBreakEntity(
                timestamp: now.toEpochMilli(), unlockedUntil: until.toEpochMilli(),
                date: date, levelCost: 1, overCap: overCap
            )
            _ = try LockBreakDao.insert(db, entity)
            try DayRecordDao.insertIfAbsent(db, DayRecordEntity(date: date))
            try DayRecordDao.recordBreak(db, date: date, writtenOff: overCap)
            try sprig.onLockBreak(db)
            return entity
        }
    }

    /// Ends an active break early (user chose to re-lock).
    public func endBreakEarly() async throws {
        try await database.write { db in
            guard let latest = try LockBreakDao.latest(db) else { return }
            if latest.unlockedUntil > time.nowMillis() {
                try LockBreakDao.setUnlockedUntil(db, id: latest.id, until: time.nowMillis())
            }
        }
    }

    public func recordProtectionGap(startMillis: Int, endMillis: Int, reason: String) async throws {
        try await database.write { db in
            let date = time.todayKey()
            try ProtectionGapDao.insert(db, ProtectionGapEntity(date: date, startMillis: startMillis, endMillis: endMillis, reason: reason))
            try DayRecordDao.insertIfAbsent(db, DayRecordEntity(date: date))
            try DayRecordDao.markUnprotected(db, date)
        }
    }

    public func observeGapsToday() -> AsyncStream<[ProtectionGapEntity]> {
        time.observeToday().flatMapLatest { date in
            database.observe { try ProtectionGapDao.forDate($0, date.description) }
        }.removeDuplicates()
    }

    public func observeBreakActive() -> AsyncStream<Instant?> {
        combineLatest(database.observe { try LockBreakDao.latest($0) }, time.ticker(1_000)).mapLatest { pair -> Instant? in
            let (latest, now) = pair
            guard let until = latest?.unlockedUntil, until > now else { return nil }
            return Instant.ofEpochMilli(until)
        }.removeDuplicates()
    }

    // MARK: - Inside a transaction

    /// The lock's state from one consistent read. `weekSince` is the start of the rolling week the
    /// break cap counts over.
    private func state(_ db: Database, today: LocalDate, weekSince: Int, gapDate: String) throws -> LockState {
        let latestBreak = try LockBreakDao.latest(db)
        let now = time.now()
        let until = latestBreak.map { Instant.ofEpochMilli($0.unlockedUntil) }.flatMap { $0.isAfter(now) ? $0 : nil }
        return LockState(
            settings: try KeptPreferences.currentSettings(db),
            today: try habits.summary(db, today),
            breakActiveUntil: until,
            breaksUsedThisWeek: try LockBreakDao.since(db, weekSince).count,
            userExceptions: [],
            unprotectedToday: try ProtectionGapDao.countForDate(db, gapDate) > 0,
            weekly: try weeklyGoals.thisWeek(db, today)
        )
    }
}
