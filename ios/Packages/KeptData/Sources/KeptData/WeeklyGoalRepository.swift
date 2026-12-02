// Port of core/data/WeeklyGoalRepository.kt.

internal import GRDB
import KeptCore

/// An active weekly goal and its current week, worked out by `WeeklyGoalRules.week`.
/// `loggedTodayAt` is when today's session was logged (epoch millis), or nil with none: a must-do
/// session only keeps the day when it is logged before the give-up time (story #176).
public struct WeeklyGoalWeek: Equatable, Sendable {
    public var goal: WeeklyGoalEntity
    public var week: WeeklyGoalRules.Week
    public var loggedTodayAt: Int?

    public init(goal: WeeklyGoalEntity, week: WeeklyGoalRules.Week, loggedTodayAt: Int? = nil) {
        self.goal = goal
        self.week = week
        self.loggedTodayAt = loggedTodayAt
    }

    public var id: Int { goal.id }
}

extension Array where Element == WeeklyGoalWeek {
    /// For each goal whose today is a must-do day, when its session was logged, or nil: what
    /// `WeeklyHold.allInTime` and `missed` ask about.
    public func mustDoLoggedAt() -> [Int?] {
        filter(\.week.todayCounts).map(\.loggedTodayAt)
    }
}

/// A weekly goal to add: its activity, days a week and target (`targetValue` and `unit` both nil for none).
public struct WeeklyGoalSpec: Equatable, Sendable {
    public var title: String
    public var daysPerWeek: Int
    public var targetValue: Int?
    public var unit: String?

    public init(title: String, daysPerWeek: Int, targetValue: Int?, unit: String?) {
        self.title = title
        self.daysPerWeek = daysPerWeek
        self.targetValue = targetValue
        self.unit = unit
    }
}

/// What a write throws for a value it will not store, where the Android code's `require` throws
/// `IllegalArgumentException`. Thrown, not a crash: the screens enforce the same limits, and this
/// is the last guard behind them.
public struct IllegalArgumentError: Error, Equatable, Sendable {
    public var message: String

    public init(_ message: String) {
        self.message = message
    }
}

/// Weekly goals (issue #165): "X days a week", at most one session a day. The week's progress is
/// never stored; every read counts `weekly_goal_entries` for the Sunday-to-Saturday week that
/// holds today's local date, so an edit or an undo cannot leave a count behind.
public struct WeeklyGoalRepository: Sendable {
    let database: KeptDatabase
    private let time: TimeSource

    public init(goalDao: WeeklyGoalDao, entryDao: WeeklyGoalEntryDao, time: TimeSource) {
        database = .shared(goalDao.database, entryDao.database)
        self.time = time
    }

    public func observeGoals() -> AsyncStream<[WeeklyGoalEntity]> {
        database.observe { try WeeklyGoalDao.active($0) }
    }

    /// The active goals with this week's state; emits again on a new day, a session, an undo or an edit.
    public func observeThisWeek() -> AsyncStream<[WeeklyGoalWeek]> {
        time.observeToday().flatMapLatest { today in
            database.observe { try thisWeek($0, today) }
        }.removeDuplicates()
    }

    public func thisWeek() async throws -> [WeeklyGoalWeek] {
        try await database.read { try thisWeek($0) }
    }

    /// Adds a goal that counts from today. Returns the new id, or nil when there are already
    /// `WeeklyGoalRules.maxGoals` active goals and nothing was added. Daily habits are not counted.
    /// `targetValue` and `unit` are how much each session is (story #205), or both nil for none.
    ///
    /// The count and the insert are one transaction, so two saves at once cannot both see room
    /// for one more.
    public func addGoal(title: String, daysPerWeek: Int, targetValue: Int? = nil, unit: String? = nil) async throws -> Int? {
        let name = try checked(title, daysPerWeek)
        try checkedTarget(targetValue, unit)
        return try await database.write { db in
            if !WeeklyGoalRules.canAdd(try WeeklyGoalDao.active(db).count) { return nil }
            return try WeeklyGoalDao.insert(
                db,
                WeeklyGoalEntity(
                    title: name, iconKey: HabitIconRules.forName(name), daysPerWeek: daysPerWeek,
                    createdAt: time.nowMillis(), effectiveFrom: time.todayKey(),
                    // After every daily habit and weekly goal in Your promises (#236).
                    sortOrder: try Daos.nextOrder(db),
                    targetValue: targetValue, unit: unit
                )
            )
        }
    }

    /// Replaces the active goals with `goals`, each counting from today, in one transaction
    /// (onboarding's "Start today", #207). Running it again leaves the same set, so a "Start
    /// today" retried after the process died cannot add a goal twice or run into
    /// `WeeklyGoalRules.maxGoals`. Removed goals keep their rows and sessions, as `removeGoal`'s do.
    public func replaceAll(_ goals: [WeeklyGoalSpec]) async throws {
        guard goals.count <= WeeklyGoalRules.maxGoals else {
            throw IllegalArgumentError("at most \(WeeklyGoalRules.maxGoals) weekly goals")
        }
        var rows: [WeeklyGoalEntity] = []
        for (i, g) in goals.enumerated() {
            let name = try checked(g.title, g.daysPerWeek)
            try checkedTarget(g.targetValue, g.unit)
            rows.append(
                WeeklyGoalEntity(
                    title: name, iconKey: HabitIconRules.forName(name), daysPerWeek: g.daysPerWeek,
                    createdAt: time.nowMillis(), effectiveFrom: time.todayKey(), sortOrder: i,
                    targetValue: g.targetValue, unit: g.unit
                )
            )
        }
        let replacement = rows
        try await database.write { try WeeklyGoalDao.replaceActive($0, replacement) }
    }

    /// Changes a goal's activity, days a week and target (both nil for none). The target has no
    /// default: a caller that meant to keep it passes it back, so it is never erased by omission
    /// (review on #206). The new days a week apply to the current week at once and logged
    /// sessions are kept; the day the goal started counting does not move.
    /// Returns false when there is no such active goal.
    ///
    /// One conditional UPDATE, not a read and a write of the whole row: an edit racing a remove
    /// used to be able to write `isActive = 1` back over it, bringing the goal back and, with three
    /// others added meanwhile, passing `WeeklyGoalRules.maxGoals` (review on #177).
    public func updateGoal(id: Int, title: String, daysPerWeek: Int, targetValue: Int?, unit: String?) async throws -> Bool {
        let name = try checked(title, daysPerWeek)
        try checkedTarget(targetValue, unit)
        return try await database.write { db in
            try WeeklyGoalDao.updateActive(
                db, id: id, title: name, iconKey: HabitIconRules.forName(name), daysPerWeek: daysPerWeek,
                targetValue: targetValue, unit: unit
            ) > 0
        }
    }

    /// Removes a goal from the active set. Its row and its sessions stay, as a removed habit's do.
    public func removeGoal(_ id: Int) async throws {
        try await database.write { try WeeklyGoalDao.deactivate($0, id) }
    }

    /// Logs today's session. Idempotent: a second call the same day stores nothing and returns
    /// false, as does an unknown or removed goal. Returns true when a session was stored.
    public func logToday(_ goalId: Int) async throws -> Bool {
        try await database.write { try logToday($0, goalId) }
    }

    /// Removes today's session. Returns false when there was none.
    public func undoToday(_ goalId: Int) async throws -> Bool {
        try await database.write { try undoToday($0, goalId) }
    }

    // MARK: - Inside a transaction

    func thisWeek(_ db: Database) throws -> [WeeklyGoalWeek] {
        try thisWeek(db, time.today())
    }

    func thisWeek(_ db: Database, _ today: LocalDate) throws -> [WeeklyGoalWeek] {
        let entries = try WeeklyGoalEntryDao.between(
            db, from: WeeklyGoalRules.weekStart(today).description, to: WeeklyGoalRules.weekEnd(today).description
        )
        return weeks(try WeeklyGoalDao.active(db), entries, today)
    }

    func logToday(_ db: Database, _ goalId: Int) throws -> Bool {
        guard let goal = try WeeklyGoalDao.byId(db, goalId), goal.isActive else { return false }
        let entry = WeeklyGoalEntryEntity(goalId: goalId, date: time.todayKey(), completedAt: time.nowMillis())
        return try WeeklyGoalEntryDao.insertIfAbsent(db, entry) != -1
    }

    func undoToday(_ db: Database, _ goalId: Int) throws -> Bool {
        try WeeklyGoalEntryDao.delete(db, goalId: goalId, date: time.todayKey()) > 0
    }

    private func weeks(_ goals: [WeeklyGoalEntity], _ entries: [WeeklyGoalEntryEntity], _ today: LocalDate) -> [WeeklyGoalWeek] {
        let byGoal = Dictionary(grouping: entries, by: \.goalId)
        let todayKey = today.description
        return goals.compactMap { goal in
            // Nil only for a start date that cannot be read, which nothing here writes.
            guard let effectiveFrom = LocalDate.parse(goal.effectiveFrom) else { return nil }
            let mine = byGoal[goal.id] ?? []
            let rules = WeeklyGoalRules.Goal(daysPerWeek: goal.daysPerWeek, effectiveFrom: effectiveFrom)
            return WeeklyGoalWeek(
                goal: goal,
                week: WeeklyGoalRules.week(goal: rules, sessionDates: Set(mine.compactMap { LocalDate.parse($0.date) }), today: today),
                loggedTodayAt: mine.first { $0.date == todayKey }?.completedAt
            )
        }
    }

    /// The name as saved. The setup screen enforces the same limits; this is the last guard.
    private func checked(_ title: String, _ daysPerWeek: Int) throws -> String {
        let name = KotlinText.trim(title)
        guard !name.isEmpty && KotlinText.length(name) <= HabitDraft.maxTitle else {
            throw IllegalArgumentError("weekly goal title must be 1 to \(HabitDraft.maxTitle) characters")
        }
        guard WeeklyGoalRules.isValidDaysPerWeek(daysPerWeek) else {
            throw IllegalArgumentError("days per week must be \(WeeklyGoalRules.minDays) to \(WeeklyGoalRules.maxDays)")
        }
        return name
    }

    /// A target is 1 to `HabitDraft.maxTarget` in a named unit, or no target at all: both nil.
    private func checkedTarget(_ targetValue: Int?, _ unit: String?) throws {
        if targetValue == nil && unit == nil { return }
        guard let targetValue, (1...HabitDraft.maxTarget).contains(targetValue) else {
            throw IllegalArgumentError("weekly goal target must be 1 to \(HabitDraft.maxTarget)")
        }
        guard let unit, !KotlinText.isBlank(unit) else {
            throw IllegalArgumentError("weekly goal target needs a unit")
        }
    }
}
