// Port of core/data/HabitRepository.kt.

internal import GRDB
import KeptCore

public struct HabitToday: Equatable, Sendable {
    public var habit: HabitEntity
    public var entry: HabitEntryEntity?
    /// Epoch millis of that day's give-up time. A tick after it still shows as done but no longer
    /// counts toward the day (issue #7). `Int.max` means "not known here, treat as on time".
    public var dueMillis: Int

    public init(habit: HabitEntity, entry: HabitEntryEntity?, dueMillis: Int = Int.max) {
        self.habit = habit
        self.entry = entry
        self.dueMillis = dueMillis
    }

    public var id: Int { habit.id }
    public var progress: Int { entry?.progressValue ?? 0 }
    public var isDone: Bool { entry?.completedAt != nil }
    /// Done, and done in time to count for today.
    public var countsToday: Bool {
        guard let completedAt = entry?.completedAt else { return false }
        return completedAt < dueMillis
    }
    /// Done, but after the give-up time, so it does nothing for today.
    public var late: Bool { isDone && !countsToday }
    /// 0..1
    public var fraction: Double { isDone ? 1 : 0 }
    public var progressLabel: String {
        switch habit.proofType {
        case .manual: isDone ? "Done" : ""
        case .photo: isDone ? "Done" : "Photo"
        }
    }
    public var subtitle: String {
        habit.targetValue > 1 ? "\(habit.targetValue) \(habit.unit)" : habit.unit
    }
}

public struct TodaySummary: Equatable, Sendable {
    public var habits: [HabitToday]

    public init(habits: [HabitToday]) {
        self.habits = habits
    }

    public var total: Int { habits.count }
    public var done: Int { habits.filter(\.isDone).count }
    public var remaining: Int { total - done }
    public var allDone: Bool { total > 0 && remaining == 0 }
    /// Habits ticked before the give-up time. Only these count for the day.
    public var doneOnTime: Int { habits.filter(\.countsToday).count }
    public var allDoneOnTime: Bool { total > 0 && doneOnTime == total }
    /// At least one habit was ticked after the give-up time, so today cannot be kept.
    public var anyLate: Bool { habits.contains(where: \.late) }
}

/// Habit completion transitions that other layers react to.
public enum HabitEvent: Equatable, Sendable {
    case completed(Completed)
    case undone(Undone)

    /// `beforeDue` is false when the tick landed after the give-up time, so it counts for nothing.
    /// `habitCount` and `minutesBeforeDue` describe the day this tick landed in; they feed the
    /// `day_completed` event when the tick was the last one (issue #9).
    public struct Completed: Equatable, Sendable {
        public var habit: HabitEntity
        public var allDoneNow: Bool
        public var beforeDue: Bool
        public var habitCount: Int
        public var minutesBeforeDue: Int

        public init(habit: HabitEntity, allDoneNow: Bool, beforeDue: Bool, habitCount: Int = 0, minutesBeforeDue: Int = 0) {
            self.habit = habit
            self.allDoneNow = allDoneNow
            self.beforeDue = beforeDue
            self.habitCount = habitCount
            self.minutesBeforeDue = minutesBeforeDue
        }
    }

    public struct Undone: Equatable, Sendable {
        public var habit: HabitEntity

        public init(habit: HabitEntity) {
            self.habit = habit
        }
    }
}

public struct HabitRepository: Sendable {
    let database: KeptDatabase
    private let time: TimeSource

    /// The data access objects and `prefs` all belong to one `KeptDatabase`; every operation here
    /// is a single read or a single transaction on it.
    public init(habitDao: HabitDao, entryDao: HabitEntryDao, dayDao: DayRecordDao, prefs: KeptPreferences, time: TimeSource) {
        database = .shared(habitDao.database, entryDao.database, dayDao.database, prefs.database)
        self.time = time
    }

    /// Epoch millis of `date`'s give-up time, from the settings in effect now.
    private func dueMillis(_ date: LocalDate, _ settings: Settings) -> Int {
        GiveUpTime.instantFor(date: date, lockFromMinute: settings.lockFromMinute, dueMinute: settings.dueMinute, zone: time.zone()).toEpochMilli()
    }

    public func observeHabits() -> AsyncStream<[HabitEntity]> {
        database.observe { try HabitDao.active($0) }
    }

    public func observeToday() -> AsyncStream<TodaySummary> {
        time.observeToday().flatMapLatest { date in
            database.observe { try summary($0, date) }
        }.removeDuplicates()
    }

    public func observeHabit(_ id: Int) -> AsyncStream<HabitToday?> {
        time.observeToday().flatMapLatest { date in
            database.observe { db -> HabitToday? in
                guard let habit = try HabitDao.byId(db, id) else { return nil }
                let entry = try HabitEntryDao.forHabitOnDate(db, habitId: id, date: date.description)
                return HabitToday(habit: habit, entry: entry, dueMillis: dueMillis(date, try KeptPreferences.currentSettings(db)))
            }
        }.removeDuplicates()
    }

    public func today() async throws -> TodaySummary {
        try await database.read { try today($0) }
    }

    /// Adds a habit at the end of Your promises, after every daily habit and weekly goal (#236).
    public func addHabit(title: String, iconKey: String, proofType: ProofType, targetValue: Int, unit: String) async throws -> Int {
        try await database.write { try addHabit($0, title: title, iconKey: iconKey, proofType: proofType, targetValue: targetValue, unit: unit) }
    }

    /// Adds a habit only while there are fewer than `HabitLimits.maxHabits` (issue #134): the
    /// disabled "Add a habit" button is not the only guard, since two Add pages can be open at once.
    /// Returns the new id, or nil when the limit is reached and nothing was added.
    ///
    /// The count and the insert are one transaction, so two saves at once cannot both see room
    /// for one more.
    public func addHabitWithinLimit(title: String, iconKey: String, proofType: ProofType, targetValue: Int, unit: String) async throws -> Int? {
        try await database.write { db in
            if !HabitLimits.canAdd(try HabitDao.active(db).count) { return nil }
            return try addHabit(db, title: title, iconKey: iconKey, proofType: proofType, targetValue: targetValue, unit: unit)
        }
    }

    public func updateHabit(_ habit: HabitEntity) async throws {
        try await database.write { try HabitDao.update($0, habit) }
    }

    public func removeHabit(_ id: Int) async throws {
        try await database.write { try HabitDao.deactivate($0, id) }
    }

    /// Replace the active habit set (used by onboarding).
    public func replaceAll(_ habits: [HabitEntity]) async throws {
        try await database.write { db in
            for habit in try HabitDao.active(db) { try HabitDao.deactivate(db, habit.id) }
            for (i, habit) in habits.enumerated() {
                var fresh = habit
                fresh.id = 0
                fresh.sortOrder = i
                fresh.createdAt = time.nowMillis()
                _ = try HabitDao.insert(db, fresh)
            }
        }
    }

    public func markDone(habitId: Int, photoPath: String? = nil) async throws -> HabitEvent.Completed? {
        try await database.write { try markDone($0, habitId: habitId, photoPath: photoPath) }
    }

    public func undo(_ habitId: Int) async throws -> HabitEvent.Undone? {
        try await database.write { try undo($0, habitId) }
    }

    public func syncCounts(date: String, summary: TodaySummary? = nil) async throws {
        try await database.write { try syncCounts($0, date: date, summary: summary) }
    }

    // MARK: - Inside a transaction

    func summary(_ db: Database, _ date: LocalDate) throws -> TodaySummary {
        let habits = try HabitDao.active(db)
        var byHabit: [Int: HabitEntryEntity] = [:]
        for entry in try HabitEntryDao.forDate(db, date.description) { byHabit[entry.habitId] = entry }
        let due = dueMillis(date, try KeptPreferences.currentSettings(db))
        return TodaySummary(habits: habits.map { HabitToday(habit: $0, entry: byHabit[$0.id], dueMillis: due) })
    }

    func today(_ db: Database) throws -> TodaySummary {
        try summary(db, time.today())
    }

    func addHabit(_ db: Database, title: String, iconKey: String, proofType: ProofType, targetValue: Int, unit: String) throws -> Int {
        let order = try Daos.nextOrder(db)
        return try HabitDao.insert(
            db,
            HabitEntity(
                title: KotlinText.trim(title), iconKey: iconKey, proofType: proofType,
                targetValue: targetValue, unit: unit, sortOrder: order, createdAt: time.nowMillis()
            )
        )
    }

    func markDone(_ db: Database, habitId: Int, photoPath: String?) throws -> HabitEvent.Completed? {
        guard let habit = try HabitDao.byId(db, habitId) else { return nil }
        let date = time.todayKey()
        var cur = try HabitEntryDao.forHabitOnDate(db, habitId: habitId, date: date) ?? HabitEntryEntity(habitId: habitId, date: date)
        if cur.completedAt != nil { return nil }
        let now = time.nowMillis()
        cur.progressValue = habit.targetValue
        cur.completedAt = now
        cur.photoPath = photoPath ?? cur.photoPath
        _ = try HabitEntryDao.upsert(db, cur)
        let summary = try today(db)
        try syncCounts(db, date: date, summary: summary)
        // Time only moves forward within a day, so "this tick was on time and everything is now
        // ticked" is the same thing as "the whole day was done on time".
        let due = dueMillis(time.today(), try KeptPreferences.currentSettings(db))
        return HabitEvent.Completed(
            habit: habit,
            allDoneNow: summary.allDone,
            beforeDue: now < due,
            habitCount: summary.total,
            minutesBeforeDue: max((due - now) / 60_000, 0)
        )
    }

    func undo(_ db: Database, _ habitId: Int) throws -> HabitEvent.Undone? {
        guard let habit = try HabitDao.byId(db, habitId) else { return nil }
        let date = time.todayKey()
        guard var cur = try HabitEntryDao.forHabitOnDate(db, habitId: habitId, date: date) else { return nil }
        if cur.completedAt == nil { return nil }
        cur.progressValue = 0
        cur.completedAt = nil
        cur.photoPath = nil
        _ = try HabitEntryDao.upsert(db, cur)
        try syncCounts(db, date: date, summary: nil)
        return HabitEvent.Undone(habit: habit)
    }

    func syncCounts(_ db: Database, date: String, summary: TodaySummary?) throws {
        let s = try summary ?? today(db)
        try DayRecordDao.insertIfAbsent(db, DayRecordEntity(date: date, habitsTotal: s.total))
        try DayRecordDao.setHabitCounts(db, date: date, done: s.done, total: s.total)
    }
}
