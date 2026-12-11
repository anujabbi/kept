// Port of core/data/db/Daos.kt.
//
// Each data access object has the Android one's queries under the same names. A query that reads
// is one read; one that writes is one transaction. The `static` forms take an open connection, so
// a repository can put several of them in a single transaction.
//
// Not here: `AllowedAppDao` (see `LockExceptions`) and `DayRecordDao.addLockedTime`.

internal import GRDB
import KeptCore

public enum Daos {
    /// The next place in Your promises (#236): daily habits and weekly goals share one `sortOrder`,
    /// so a new one of either kind goes after every active one of both.
    public static let nextPromiseOrder =
        "SELECT COALESCE(MAX(sortOrder), -1) + 1 FROM "
        + "(SELECT sortOrder FROM habits WHERE isActive = 1 UNION ALL SELECT sortOrder FROM weekly_goals WHERE isActive = 1)"

    static func nextOrder(_ db: Database) throws -> Int {
        try Int.fetchOne(db, sql: nextPromiseOrder) ?? 0
    }
}

// MARK: - HabitDao

public struct HabitDao: Sendable {
    let database: KeptDatabase

    public func observeActive() -> AsyncStream<[HabitEntity]> { database.observe { try Self.active($0) } }
    public func active() async throws -> [HabitEntity] { try await database.read { try Self.active($0) } }
    public func byId(_ id: Int) async throws -> HabitEntity? { try await database.read { try Self.byId($0, id) } }
    public func observeById(_ id: Int) -> AsyncStream<HabitEntity?> { database.observe { try Self.byId($0, id) } }
    public func nextOrder() async throws -> Int { try await database.read { try Daos.nextOrder($0) } }
    public func insert(_ habit: HabitEntity) async throws -> Int { try await database.write { try Self.insert($0, habit) } }
    public func update(_ habit: HabitEntity) async throws { try await database.write { try Self.update($0, habit) } }
    public func deactivate(_ id: Int) async throws { try await database.write { try Self.deactivate($0, id) } }
    public func clear() async throws { try await database.write { try $0.execute(sql: "DELETE FROM habits") } }

    static func active(_ db: Database) throws -> [HabitEntity] {
        try HabitEntity.fetchAll(db, "SELECT * FROM habits WHERE isActive = 1 ORDER BY sortOrder, id")
    }

    static func activeCount(_ db: Database) throws -> Int {
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM habits WHERE isActive = 1") ?? 0
    }

    static func byId(_ db: Database, _ id: Int) throws -> HabitEntity? {
        try HabitEntity.fetchOne(db, "SELECT * FROM habits WHERE id = ?", [id])
    }

    static func insert(_ db: Database, _ h: HabitEntity) throws -> Int {
        try db.execute(
            sql: "INSERT INTO habits (id, title, iconKey, proofType, targetValue, unit, sortOrder, isActive, createdAt) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
            arguments: [autoId(h.id), h.title, h.iconKey, h.proofType.rawValue, h.targetValue, h.unit, h.sortOrder, h.isActive, h.createdAt]
        )
        return Int(db.lastInsertedRowID)
    }

    static func update(_ db: Database, _ h: HabitEntity) throws {
        try db.execute(
            sql: "UPDATE habits SET title = ?, iconKey = ?, proofType = ?, targetValue = ?, unit = ?, sortOrder = ?, isActive = ?, createdAt = ? WHERE id = ?",
            arguments: [h.title, h.iconKey, h.proofType.rawValue, h.targetValue, h.unit, h.sortOrder, h.isActive, h.createdAt, h.id]
        )
    }

    static func deactivate(_ db: Database, _ id: Int) throws {
        try db.execute(sql: "UPDATE habits SET isActive = 0 WHERE id = ?", arguments: [id])
    }
}

// MARK: - HabitEntryDao

public struct HabitEntryDao: Sendable {
    let database: KeptDatabase

    public func observeForDate(_ date: String) -> AsyncStream<[HabitEntryEntity]> { database.observe { try Self.forDate($0, date) } }
    public func forDate(_ date: String) async throws -> [HabitEntryEntity] { try await database.read { try Self.forDate($0, date) } }

    public func forHabitOnDate(habitId: Int, date: String) async throws -> HabitEntryEntity? {
        try await database.read { try Self.forHabitOnDate($0, habitId: habitId, date: date) }
    }

    public func observeForHabitOnDate(habitId: Int, date: String) -> AsyncStream<HabitEntryEntity?> {
        database.observe { try Self.forHabitOnDate($0, habitId: habitId, date: date) }
    }

    public func upsert(_ entry: HabitEntryEntity) async throws -> Int { try await database.write { try Self.upsert($0, entry) } }

    public func upsertAll(_ entries: [HabitEntryEntity]) async throws {
        try await database.write { db in
            for entry in entries { _ = try Self.upsert(db, entry) }
        }
    }

    public func between(from: String, to: String) async throws -> [HabitEntryEntity] {
        try await database.read { try HabitEntryEntity.fetchAll($0, "SELECT * FROM habit_entries WHERE date BETWEEN ? AND ?", [from, to]) }
    }

    public func clear() async throws { try await database.write { try $0.execute(sql: "DELETE FROM habit_entries") } }

    static func forDate(_ db: Database, _ date: String) throws -> [HabitEntryEntity] {
        try HabitEntryEntity.fetchAll(db, "SELECT * FROM habit_entries WHERE date = ?", [date])
    }

    static func forHabitOnDate(_ db: Database, habitId: Int, date: String) throws -> HabitEntryEntity? {
        try HabitEntryEntity.fetchOne(db, "SELECT * FROM habit_entries WHERE habitId = ? AND date = ? LIMIT 1", [habitId, date])
    }

    /// Replaces the habit's row for that date, if there is one.
    static func upsert(_ db: Database, _ e: HabitEntryEntity) throws -> Int {
        try db.execute(
            sql: "INSERT OR REPLACE INTO habit_entries (id, habitId, date, progressValue, completedAt, photoPath) VALUES (?, ?, ?, ?, ?, ?)",
            arguments: [autoId(e.id), e.habitId, e.date, e.progressValue, e.completedAt, e.photoPath]
        )
        return Int(db.lastInsertedRowID)
    }
}

// MARK: - DayRecordDao

public struct DayRecordDao: Sendable {
    let database: KeptDatabase

    public func observe(_ date: String) -> AsyncStream<DayRecordEntity?> { database.observe { try Self.get($0, date) } }
    public func get(_ date: String) async throws -> DayRecordEntity? { try await database.read { try Self.get($0, date) } }
    public func observeHistory(_ limit: Int) -> AsyncStream<[DayRecordEntity]> { database.observe { try Self.history($0, limit) } }

    public func between(from: String, to: String) async throws -> [DayRecordEntity] {
        try await database.read { try Self.between($0, from: from, to: to) }
    }

    public func observeBetween(from: String, to: String) -> AsyncStream<[DayRecordEntity]> {
        database.observe { try Self.between($0, from: from, to: to) }
    }

    public func insertIfAbsent(_ record: DayRecordEntity) async throws { try await database.write { try Self.insertIfAbsent($0, record) } }
    public func upsert(_ record: DayRecordEntity) async throws { try await database.write { try Self.upsert($0, record) } }

    public func recordBreak(date: String, writtenOff: Bool) async throws {
        try await database.write { try Self.recordBreak($0, date: date, writtenOff: writtenOff) }
    }

    public func markUnprotected(_ date: String) async throws { try await database.write { try Self.markUnprotected($0, date) } }

    public func setHabitCounts(date: String, done: Int, total: Int) async throws {
        try await database.write { try Self.setHabitCounts($0, date: date, done: done, total: total) }
    }

    public func clear() async throws { try await database.write { try $0.execute(sql: "DELETE FROM day_records") } }

    static func get(_ db: Database, _ date: String) throws -> DayRecordEntity? {
        try DayRecordEntity.fetchOne(db, "SELECT * FROM day_records WHERE date = ?", [date])
    }

    static func history(_ db: Database, _ limit: Int) throws -> [DayRecordEntity] {
        try DayRecordEntity.fetchAll(db, "SELECT * FROM day_records WHERE finalized = 1 ORDER BY date DESC LIMIT ?", [limit])
    }

    static func between(_ db: Database, from: String, to: String) throws -> [DayRecordEntity] {
        try DayRecordEntity.fetchAll(db, "SELECT * FROM day_records WHERE date BETWEEN ? AND ? ORDER BY date", [from, to])
    }

    static func insertIfAbsent(_ db: Database, _ r: DayRecordEntity) throws { try insert(db, r, "INSERT OR IGNORE") }
    static func upsert(_ db: Database, _ r: DayRecordEntity) throws { try insert(db, r, "INSERT OR REPLACE") }

    private static func insert(_ db: Database, _ r: DayRecordEntity, _ verb: String) throws {
        try db.execute(
            sql: "\(verb) INTO day_records (date, habitsDone, habitsTotal, breaksUsed, unprotected, broken, writtenOff, countedForStreak, "
                + "shieldConsumed, levelEnd, formId, streakEnd, finalized, weeklyDue, weeklyDone, weeklyMissed) "
                + "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            arguments: [
                r.date, r.habitsDone, r.habitsTotal, r.breaksUsed, r.unprotected, r.broken, r.writtenOff, r.countedForStreak,
                r.shieldConsumed, r.levelEnd, r.formId, r.streakEnd, r.finalized, r.weeklyDue, r.weeklyDone, r.weeklyMissed,
            ]
        )
    }

    static func recordBreak(_ db: Database, date: String, writtenOff: Bool) throws {
        try db.execute(
            sql: "UPDATE day_records SET breaksUsed = breaksUsed + 1, broken = 1, writtenOff = writtenOff OR ? WHERE date = ?",
            arguments: [writtenOff, date]
        )
    }

    static func markUnprotected(_ db: Database, _ date: String) throws {
        try db.execute(sql: "UPDATE day_records SET unprotected = 1 WHERE date = ?", arguments: [date])
    }

    static func setHabitCounts(_ db: Database, date: String, done: Int, total: Int) throws {
        try db.execute(sql: "UPDATE day_records SET habitsDone = ?, habitsTotal = ? WHERE date = ?", arguments: [done, total, date])
    }
}

// MARK: - LockBreakDao

public struct LockBreakDao: Sendable {
    let database: KeptDatabase

    public func observeSince(_ since: Int) -> AsyncStream<[LockBreakEntity]> { database.observe { try Self.since($0, since) } }
    public func since(_ since: Int) async throws -> [LockBreakEntity] { try await database.read { try Self.since($0, since) } }
    public func observeLatest() -> AsyncStream<LockBreakEntity?> { database.observe { try Self.latest($0) } }
    public func insert(_ b: LockBreakEntity) async throws -> Int { try await database.write { try Self.insert($0, b) } }

    public func setUnlockedUntil(id: Int, until: Int) async throws {
        try await database.write { try Self.setUnlockedUntil($0, id: id, until: until) }
    }

    public func clear() async throws { try await database.write { try $0.execute(sql: "DELETE FROM lock_breaks") } }

    static func since(_ db: Database, _ since: Int) throws -> [LockBreakEntity] {
        try LockBreakEntity.fetchAll(db, "SELECT * FROM lock_breaks WHERE timestamp >= ? ORDER BY timestamp DESC", [since])
    }

    static func latest(_ db: Database) throws -> LockBreakEntity? {
        try LockBreakEntity.fetchOne(db, "SELECT * FROM lock_breaks ORDER BY timestamp DESC LIMIT 1")
    }

    /// The breaks recorded against one day. Android's rollover reads every break ever taken and
    /// keeps that day's; the rows are the same.
    static func forDate(_ db: Database, _ date: String) throws -> [LockBreakEntity] {
        try LockBreakEntity.fetchAll(db, "SELECT * FROM lock_breaks WHERE date = ? ORDER BY timestamp DESC", [date])
    }

    static func insert(_ db: Database, _ b: LockBreakEntity) throws -> Int {
        try db.execute(
            sql: "INSERT INTO lock_breaks (id, timestamp, unlockedUntil, date, levelCost, overCap) VALUES (?, ?, ?, ?, ?, ?)",
            arguments: [autoId(b.id), b.timestamp, b.unlockedUntil, b.date, b.levelCost, b.overCap]
        )
        return Int(db.lastInsertedRowID)
    }

    static func setUnlockedUntil(_ db: Database, id: Int, until: Int) throws {
        try db.execute(sql: "UPDATE lock_breaks SET unlockedUntil = ? WHERE id = ?", arguments: [until, id])
    }
}

// MARK: - ProtectionGapDao

public struct ProtectionGapDao: Sendable {
    let database: KeptDatabase

    public func observeForDate(_ date: String) -> AsyncStream<[ProtectionGapEntity]> { database.observe { try Self.forDate($0, date) } }
    public func countForDate(_ date: String) async throws -> Int { try await database.read { try Self.countForDate($0, date) } }
    public func insert(_ gap: ProtectionGapEntity) async throws { try await database.write { try Self.insert($0, gap) } }
    public func clear() async throws { try await database.write { try $0.execute(sql: "DELETE FROM protection_gaps") } }

    static func forDate(_ db: Database, _ date: String) throws -> [ProtectionGapEntity] {
        try ProtectionGapEntity.fetchAll(db, "SELECT * FROM protection_gaps WHERE date = ? ORDER BY startMillis", [date])
    }

    static func countForDate(_ db: Database, _ date: String) throws -> Int {
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM protection_gaps WHERE date = ?", arguments: [date]) ?? 0
    }

    static func insert(_ db: Database, _ g: ProtectionGapEntity) throws {
        try db.execute(
            sql: "INSERT INTO protection_gaps (id, date, startMillis, endMillis, reason) VALUES (?, ?, ?, ?, ?)",
            arguments: [autoId(g.id), g.date, g.startMillis, g.endMillis, g.reason]
        )
    }
}

// MARK: - GalleryDao

public struct GalleryDao: Sendable {
    let database: KeptDatabase

    public func observeAll() -> AsyncStream<[GalleryEntryEntity]> { database.observe { try Self.all($0) } }
    public func observeUnseen() -> AsyncStream<[GalleryEntryEntity]> { database.observe { try Self.unseen($0) } }
    public func insert(_ e: GalleryEntryEntity) async throws -> Int { try await database.write { try Self.insert($0, e) } }
    public func markSeen(_ id: Int) async throws { try await database.write { try $0.execute(sql: "UPDATE gallery SET seen = 1 WHERE id = ?", arguments: [id]) } }
    public func markAllSeen() async throws { try await database.write { try $0.execute(sql: "UPDATE gallery SET seen = 1") } }
    public func count() async throws -> Int { try await database.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM gallery") ?? 0 } }
    public func clear() async throws { try await database.write { try $0.execute(sql: "DELETE FROM gallery") } }

    static func all(_ db: Database) throws -> [GalleryEntryEntity] {
        try GalleryEntryEntity.fetchAll(db, "SELECT * FROM gallery ORDER BY unlockedDate DESC, id DESC")
    }

    static func unseen(_ db: Database) throws -> [GalleryEntryEntity] {
        try GalleryEntryEntity.fetchAll(db, "SELECT * FROM gallery WHERE seen = 0 ORDER BY id")
    }

    static func insert(_ db: Database, _ e: GalleryEntryEntity) throws -> Int {
        try db.execute(
            sql: "INSERT INTO gallery (id, formId, unlockedDate, streakAtUnlock, seen) VALUES (?, ?, ?, ?, ?)",
            arguments: [autoId(e.id), e.formId, e.unlockedDate, e.streakAtUnlock, e.seen]
        )
        return Int(db.lastInsertedRowID)
    }
}

// MARK: - WeeklyGoalDao

public struct WeeklyGoalDao: Sendable {
    let database: KeptDatabase

    public func observeActive() -> AsyncStream<[WeeklyGoalEntity]> { database.observe { try Self.active($0) } }
    public func active() async throws -> [WeeklyGoalEntity] { try await database.read { try Self.active($0) } }
    public func byId(_ id: Int) async throws -> WeeklyGoalEntity? { try await database.read { try Self.byId($0, id) } }
    public func insert(_ goal: WeeklyGoalEntity) async throws -> Int { try await database.write { try Self.insert($0, goal) } }
    public func deactivate(_ id: Int) async throws { try await database.write { try Self.deactivate($0, id) } }
    public func deactivateAll() async throws { try await database.write { try Self.deactivateAll($0) } }
    public func nextOrder() async throws -> Int { try await database.read { try Daos.nextOrder($0) } }

    /// Removes every active goal and adds `goals` in one transaction: all of it lands, or none.
    /// They go after the active habits in Your promises (#236), in the order given.
    public func replaceActive(_ goals: [WeeklyGoalEntity]) async throws {
        try await database.write { try Self.replaceActive($0, goals) }
    }

    /// Changes an active goal in one statement and returns the rows changed: 1, or 0 when the goal
    /// is unknown or removed. Nothing is read first, so a remove that lands at the same moment
    /// cannot be written over, and `isActive` is never written here. The target is written with
    /// the rest (story #205).
    public func updateActive(id: Int, title: String, iconKey: String, daysPerWeek: Int, targetValue: Int?, unit: String?) async throws -> Int {
        try await database.write {
            try Self.updateActive($0, id: id, title: title, iconKey: iconKey, daysPerWeek: daysPerWeek, targetValue: targetValue, unit: unit)
        }
    }

    static func active(_ db: Database) throws -> [WeeklyGoalEntity] {
        try WeeklyGoalEntity.fetchAll(db, "SELECT * FROM weekly_goals WHERE isActive = 1 ORDER BY sortOrder, id")
    }

    static func activeCount(_ db: Database) throws -> Int {
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM weekly_goals WHERE isActive = 1") ?? 0
    }

    static func byId(_ db: Database, _ id: Int) throws -> WeeklyGoalEntity? {
        try WeeklyGoalEntity.fetchOne(db, "SELECT * FROM weekly_goals WHERE id = ?", [id])
    }

    static func insert(_ db: Database, _ g: WeeklyGoalEntity) throws -> Int {
        try db.execute(
            sql: "INSERT INTO weekly_goals (id, title, iconKey, daysPerWeek, isActive, createdAt, effectiveFrom, sortOrder, targetValue, unit) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            arguments: [autoId(g.id), g.title, g.iconKey, g.daysPerWeek, g.isActive, g.createdAt, g.effectiveFrom, g.sortOrder, g.targetValue, g.unit]
        )
        return Int(db.lastInsertedRowID)
    }

    static func deactivate(_ db: Database, _ id: Int) throws {
        try db.execute(sql: "UPDATE weekly_goals SET isActive = 0 WHERE id = ?", arguments: [id])
    }

    static func deactivateAll(_ db: Database) throws {
        try db.execute(sql: "UPDATE weekly_goals SET isActive = 0 WHERE isActive = 1")
    }

    static func replaceActive(_ db: Database, _ goals: [WeeklyGoalEntity]) throws {
        try deactivateAll(db)
        let base = try Daos.nextOrder(db)
        for (i, goal) in goals.enumerated() {
            var placed = goal
            placed.sortOrder = base + i
            _ = try insert(db, placed)
        }
    }

    static func updateActive(_ db: Database, id: Int, title: String, iconKey: String, daysPerWeek: Int, targetValue: Int?, unit: String?) throws -> Int {
        try db.execute(
            sql: "UPDATE weekly_goals SET title = ?, iconKey = ?, daysPerWeek = ?, targetValue = ?, unit = ? WHERE id = ? AND isActive = 1",
            arguments: [title, iconKey, daysPerWeek, targetValue, unit, id]
        )
        return db.changesCount
    }
}

// MARK: - WeeklyGoalEntryDao

public struct WeeklyGoalEntryDao: Sendable {
    let database: KeptDatabase

    public func observeBetween(from: String, to: String) -> AsyncStream<[WeeklyGoalEntryEntity]> {
        database.observe { try Self.between($0, from: from, to: to) }
    }

    public func between(from: String, to: String) async throws -> [WeeklyGoalEntryEntity] {
        try await database.read { try Self.between($0, from: from, to: to) }
    }

    /// Returns the new row id, or -1 when the goal already has a session on that date.
    public func insertIfAbsent(_ entry: WeeklyGoalEntryEntity) async throws -> Int {
        try await database.write { try Self.insertIfAbsent($0, entry) }
    }

    /// Returns the number of rows removed: 1, or 0 when there was no session to undo.
    public func delete(goalId: Int, date: String) async throws -> Int {
        try await database.write { try Self.delete($0, goalId: goalId, date: date) }
    }

    static func between(_ db: Database, from: String, to: String) throws -> [WeeklyGoalEntryEntity] {
        try WeeklyGoalEntryEntity.fetchAll(db, "SELECT * FROM weekly_goal_entries WHERE date BETWEEN ? AND ?", [from, to])
    }

    static func forGoalOnDate(_ db: Database, goalId: Int, date: String) throws -> WeeklyGoalEntryEntity? {
        try WeeklyGoalEntryEntity.fetchOne(db, "SELECT * FROM weekly_goal_entries WHERE goalId = ? AND date = ? LIMIT 1", [goalId, date])
    }

    static func insertIfAbsent(_ db: Database, _ e: WeeklyGoalEntryEntity) throws -> Int {
        try db.execute(
            sql: "INSERT OR IGNORE INTO weekly_goal_entries (id, goalId, date, completedAt) VALUES (?, ?, ?, ?)",
            arguments: [autoId(e.id), e.goalId, e.date, e.completedAt]
        )
        return db.changesCount == 0 ? -1 : Int(db.lastInsertedRowID)
    }

    static func delete(_ db: Database, goalId: Int, date: String) throws -> Int {
        try db.execute(sql: "DELETE FROM weekly_goal_entries WHERE goalId = ? AND date = ?", arguments: [goalId, date])
        return db.changesCount
    }
}

// MARK: - PromiseDao

/// Moving a promise between every day and some days a week (#236). Each move is one transaction
/// over both stores, as `WeeklyGoalDao.replaceActive` is: the old row goes inactive (its history
/// stays) and the new one takes its place in the list with this week's progress, or nothing
/// changes at all.
public struct PromiseDao: Sendable {
    let database: KeptDatabase

    public func habit(_ id: Int) async throws -> HabitEntity? { try await database.read { try HabitDao.byId($0, id) } }
    public func goal(_ id: Int) async throws -> WeeklyGoalEntity? { try await database.read { try WeeklyGoalDao.byId($0, id) } }
    public func activeHabits() async throws -> Int { try await database.read { try HabitDao.activeCount($0) } }
    public func activeGoals() async throws -> Int { try await database.read { try WeeklyGoalDao.activeCount($0) } }

    /// The days from `from` to `to` the habit was done on.
    public func habitDone(habitId: Int, from: String, to: String) async throws -> [HabitEntryEntity] {
        try await database.read { try Self.habitDone($0, habitId: habitId, from: from, to: to) }
    }

    public func session(goalId: Int, date: String) async throws -> WeeklyGoalEntryEntity? {
        try await database.read { try WeeklyGoalEntryDao.forGoalOnDate($0, goalId: goalId, date: date) }
    }

    public func deactivateHabit(_ id: Int) async throws { try await database.write { try HabitDao.deactivate($0, id) } }
    public func deactivateGoal(_ id: Int) async throws { try await database.write { try WeeklyGoalDao.deactivate($0, id) } }
    public func insertHabit(_ habit: HabitEntity) async throws -> Int { try await database.write { try HabitDao.insert($0, habit) } }
    public func insertGoal(_ goal: WeeklyGoalEntity) async throws -> Int { try await database.write { try WeeklyGoalDao.insert($0, goal) } }
    public func insertSession(_ entry: WeeklyGoalEntryEntity) async throws -> Int { try await database.write { try WeeklyGoalEntryDao.insertIfAbsent($0, entry) } }
    public func upsertHabitEntry(_ entry: HabitEntryEntity) async throws -> Int { try await database.write { try HabitEntryDao.upsert($0, entry) } }

    /// Habit `habitId` becomes `goal`, at the habit's place, with a session for every day from
    /// `from` to `to` (this week up to today) the habit was done. Returns the goal's id, or nil
    /// with nothing changed when the habit is not active, it is the last one, or there are already
    /// `WeeklyGoalRules.maxGoals` goals.
    public func habitToGoal(habitId: Int, goal: WeeklyGoalEntity, from: String, to: String) async throws -> Int? {
        try await database.write { try Self.habitToGoal($0, habitId: habitId, goal: goal, from: from, to: to) }
    }

    /// Goal `goalId` becomes `habit`, at the goal's place; a session logged on `today` makes today
    /// done. Returns the habit's id, or nil with nothing changed when the goal is not active or
    /// there are already `HabitLimits.maxHabits` habits.
    public func goalToHabit(goalId: Int, habit: HabitEntity, today: String) async throws -> Int? {
        try await database.write { try Self.goalToHabit($0, goalId: goalId, habit: habit, today: today) }
    }

    static func habitDone(_ db: Database, habitId: Int, from: String, to: String) throws -> [HabitEntryEntity] {
        try HabitEntryEntity.fetchAll(
            db,
            "SELECT * FROM habit_entries WHERE habitId = ? AND date BETWEEN ? AND ? AND completedAt IS NOT NULL ORDER BY date",
            [habitId, from, to]
        )
    }

    static func habitToGoal(_ db: Database, habitId: Int, goal: WeeklyGoalEntity, from: String, to: String) throws -> Int? {
        guard let habit = try HabitDao.byId(db, habitId), habit.isActive else { return nil }
        let goals = try WeeklyGoalDao.activeCount(db)
        let habits = try HabitDao.activeCount(db)
        if !WeeklyGoalRules.canAdd(goals) || !HabitLimits.canRemove(habits) { return nil }
        let done = try habitDone(db, habitId: habitId, from: from, to: to)
        try HabitDao.deactivate(db, habitId)
        var placed = goal
        placed.sortOrder = habit.sortOrder
        let id = try WeeklyGoalDao.insert(db, placed)
        for entry in done {
            // The query only returns rows that have a completion time.
            guard let completedAt = entry.completedAt else { continue }
            _ = try WeeklyGoalEntryDao.insertIfAbsent(db, WeeklyGoalEntryEntity(goalId: id, date: entry.date, completedAt: completedAt))
        }
        return id
    }

    static func goalToHabit(_ db: Database, goalId: Int, habit: HabitEntity, today: String) throws -> Int? {
        guard let goal = try WeeklyGoalDao.byId(db, goalId), goal.isActive else { return nil }
        if !HabitLimits.canAdd(try HabitDao.activeCount(db)) { return nil }
        let session = try WeeklyGoalEntryDao.forGoalOnDate(db, goalId: goalId, date: today)
        try WeeklyGoalDao.deactivate(db, goalId)
        var placed = habit
        placed.sortOrder = goal.sortOrder
        let id = try HabitDao.insert(db, placed)
        if let session {
            _ = try HabitEntryDao.upsert(
                db,
                HabitEntryEntity(habitId: id, date: today, progressValue: habit.targetValue, completedAt: session.completedAt)
            )
        }
        return id
    }
}
