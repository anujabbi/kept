// Port of core/data/PromiseRepository.kt.

internal import GRDB
import KeptCore

/// Switching a saved promise between every day and some days a week (#236), atomically through
/// `PromiseDao`. The rules (where the goal starts counting, what carries over, when the lock can
/// open) are `PromiseSwitch`'s; this reads the clock and the stores for them.
public struct PromiseRepository: Sendable {
    private let database: KeptDatabase
    private let habits: HabitRepository
    private let time: TimeSource

    public init(dao: PromiseDao, habits: HabitRepository, time: TimeSource) {
        database = .shared(dao.database, habits.database)
        self.habits = habits
        self.time = time
    }

    private func startOf(_ h: HabitEntity) -> LocalDate {
        Instant.ofEpochMilli(h.createdAt).toLocalDate(zone: time.zone())
    }

    /// Whether making habit `habitId` `days` a week can open apps today while the daily lock holds
    /// (`PromiseSwitch.opensLock`). False for a habit that is gone.
    public func toWeeklyOpens(habitId: Int, days: Int) async throws -> Bool {
        try await database.read { db in
            guard let h = try HabitDao.byId(db, habitId), h.isActive else { return false }
            let today = time.today()
            let done = try PromiseDao.habitDone(db, habitId: habitId, from: WeeklyGoalRules.weekStart(today).description, to: today.description)
                .compactMap { LocalDate.parse($0.date) }
            return PromiseSwitch.opensLock(
                doneToday: done.contains(today),
                after: PromiseSwitch.weekAfter(days: days, habitStart: startOf(h), done: done, today: today)
            )
        }
    }

    /// Habit `habitId` becomes the weekly goal `d` describes, keeping its place and this week's done
    /// days. A renamed one gets the icon for its new name. Returns the goal's id, or nil when
    /// nothing changed (see `PromiseDao.habitToGoal`).
    public func toWeekly(habitId: Int, d: PromiseDraft) async throws -> Int? {
        guard let days = d.days else { return nil }
        if !d.canSave || KotlinText.length(d.name) > HabitDraft.maxTitle || !WeeklyGoalRules.isValidDaysPerWeek(days) { return nil }
        return try await database.write { db in
            guard let h = try HabitDao.byId(db, habitId) else { return nil }
            let today = time.today()
            let goal = WeeklyGoalEntity(
                title: d.name, iconKey: d.name == h.title ? h.iconKey : d.iconKey, daysPerWeek: days,
                createdAt: time.nowMillis(), effectiveFrom: PromiseSwitch.goalStart(habitStart: startOf(h), today: today).description,
                targetValue: d.goalTarget, unit: d.goalUnit
            )
            let id = try PromiseDao.habitToGoal(db, habitId: habitId, goal: goal, from: WeeklyGoalRules.weekStart(today).description, to: today.description)
            if id != nil { try habits.syncCounts(db, date: today.description, summary: nil) }
            return id
        }
    }

    /// Weekly goal `goalId` becomes the daily habit `d` describes, keeping its place; a session
    /// logged today makes today done. Returns the habit's id, or nil when nothing changed (see
    /// `PromiseDao.goalToHabit`).
    public func toDaily(goalId: Int, d: PromiseDraft) async throws -> Int? {
        if d.weekly || !d.canSave || KotlinText.length(d.name) > HabitDraft.maxTitle { return nil }
        return try await database.write { db in
            guard let g = try WeeklyGoalDao.byId(db, goalId) else { return nil }
            let h = d.habit()
            let habit = HabitEntity(
                title: h.name, iconKey: h.name == g.title ? g.iconKey : d.iconKey, proofType: h.proof,
                targetValue: h.savedTarget, unit: h.savedUnit, createdAt: time.nowMillis()
            )
            let today = time.todayKey()
            let id = try PromiseDao.goalToHabit(db, goalId: goalId, habit: habit, today: today)
            if id != nil { try habits.syncCounts(db, date: today, summary: nil) }
            return id
        }
    }
}
