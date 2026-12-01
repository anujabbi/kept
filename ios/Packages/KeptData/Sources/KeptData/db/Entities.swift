// Port of core/data/db/Entities.kt.
//
// The rows of the store, with Android's table and column names (schema version 10). Not here, as
// only Android needs them: `allowed_apps` (on iPhone the exceptions are one opaque selection, see
// `LockExceptions`) and `day_records.lockedMillis`.

internal import GRDB
import KeptCore

public struct HabitEntity: Equatable, Sendable {
    public var id: Int
    public var title: String
    public var iconKey: String
    public var proofType: ProofType
    /// Count for MANUAL (usually 1), 1 for PHOTO.
    public var targetValue: Int
    public var unit: String
    public var sortOrder: Int
    public var isActive: Bool
    public var createdAt: Int

    public init(
        id: Int = 0,
        title: String,
        iconKey: String,
        proofType: ProofType,
        targetValue: Int,
        unit: String,
        sortOrder: Int = 0,
        isActive: Bool = true,
        createdAt: Int
    ) {
        self.id = id
        self.title = title
        self.iconKey = iconKey
        self.proofType = proofType
        self.targetValue = targetValue
        self.unit = unit
        self.sortOrder = sortOrder
        self.isActive = isActive
        self.createdAt = createdAt
    }
}

public struct HabitEntryEntity: Equatable, Sendable {
    public var id: Int
    public var habitId: Int
    /// ISO local date, e.g. 2026-09-05.
    public var date: String
    /// Count for MANUAL/PHOTO.
    public var progressValue: Int
    public var completedAt: Int?
    /// Where the photo proof is, relative to `ProofFiles.directory()`.
    public var photoPath: String?

    public init(
        id: Int = 0,
        habitId: Int,
        date: String,
        progressValue: Int = 0,
        completedAt: Int? = nil,
        photoPath: String? = nil
    ) {
        self.id = id
        self.habitId = habitId
        self.date = date
        self.progressValue = progressValue
        self.completedAt = completedAt
        self.photoPath = photoPath
    }
}

/// One row per day. Created lazily, updated live, finalized by the rollover.
public struct DayRecordEntity: Equatable, Sendable {
    public var date: String
    public var habitsDone: Int
    public var habitsTotal: Int
    public var breaksUsed: Int
    public var unprotected: Bool
    public var broken: Bool
    public var writtenOff: Bool
    public var countedForStreak: Bool
    public var shieldConsumed: Bool
    public var levelEnd: Int
    public var formId: Int
    public var streakEnd: Int
    public var finalized: Bool
    /// Weekly goals whose must-do day this was (issue #165, story #176), written by the rollover.
    public var weeklyDue: Int
    /// Of those, the sessions logged before the give-up time. The day counts only if this reaches `weeklyDue`.
    public var weeklyDone: Int
    /// The names of the goals whose must-do session was missed, one per line, as they were when
    /// the day closed: history and the recap name them even after a goal is renamed or deleted.
    public var weeklyMissed: String

    public init(
        date: String,
        habitsDone: Int = 0,
        habitsTotal: Int = 0,
        breaksUsed: Int = 0,
        unprotected: Bool = false,
        broken: Bool = false,
        writtenOff: Bool = false,
        countedForStreak: Bool = false,
        shieldConsumed: Bool = false,
        levelEnd: Int = 1,
        formId: Int = 1,
        streakEnd: Int = 0,
        finalized: Bool = false,
        weeklyDue: Int = 0,
        weeklyDone: Int = 0,
        weeklyMissed: String = ""
    ) {
        self.date = date
        self.habitsDone = habitsDone
        self.habitsTotal = habitsTotal
        self.breaksUsed = breaksUsed
        self.unprotected = unprotected
        self.broken = broken
        self.writtenOff = writtenOff
        self.countedForStreak = countedForStreak
        self.shieldConsumed = shieldConsumed
        self.levelEnd = levelEnd
        self.formId = formId
        self.streakEnd = streakEnd
        self.finalized = finalized
        self.weeklyDue = weeklyDue
        self.weeklyDone = weeklyDone
        self.weeklyMissed = weeklyMissed
    }
}

public struct LockBreakEntity: Equatable, Sendable {
    public var id: Int
    public var timestamp: Int
    public var unlockedUntil: Int
    public var date: String
    public var levelCost: Int
    public var overCap: Bool

    public init(id: Int = 0, timestamp: Int, unlockedUntil: Int, date: String, levelCost: Int, overCap: Bool) {
        self.id = id
        self.timestamp = timestamp
        self.unlockedUntil = unlockedUntil
        self.date = date
        self.levelCost = levelCost
        self.overCap = overCap
    }
}

public struct ProtectionGapEntity: Equatable, Sendable {
    public var id: Int
    public var date: String
    public var startMillis: Int
    public var endMillis: Int
    public var reason: String

    public init(id: Int = 0, date: String, startMillis: Int, endMillis: Int, reason: String) {
        self.id = id
        self.date = date
        self.startMillis = startMillis
        self.endMillis = endMillis
        self.reason = reason
    }
}

public struct GalleryEntryEntity: Equatable, Sendable {
    public var id: Int
    public var formId: Int
    public var unlockedDate: String
    public var streakAtUnlock: Int
    public var seen: Bool

    public init(id: Int = 0, formId: Int, unlockedDate: String, streakAtUnlock: Int, seen: Bool = false) {
        self.id = id
        self.formId = formId
        self.unlockedDate = unlockedDate
        self.streakAtUnlock = streakAtUnlock
        self.seen = seen
    }
}

/// A weekly goal (issue #165): an activity done on `daysPerWeek` days of a Sunday-to-Saturday week.
public struct WeeklyGoalEntity: Equatable, Sendable {
    public var id: Int
    public var title: String
    public var iconKey: String
    /// 1 to 7.
    public var daysPerWeek: Int
    public var isActive: Bool
    public var createdAt: Int
    /// ISO local date the goal starts counting: the day it was set.
    public var effectiveFrom: String
    public var sortOrder: Int
    /// How much each session is, as a habit's target: 30 with `unit` "min" (story #205). Both are
    /// nil, or neither is. A session is still one tap, as a MANUAL habit's tick is; the target is
    /// the promise the row shows.
    public var targetValue: Int?
    public var unit: String?

    public init(
        id: Int = 0,
        title: String,
        iconKey: String,
        daysPerWeek: Int,
        isActive: Bool = true,
        createdAt: Int,
        effectiveFrom: String,
        sortOrder: Int = 0,
        targetValue: Int? = nil,
        unit: String? = nil
    ) {
        self.id = id
        self.title = title
        self.iconKey = iconKey
        self.daysPerWeek = daysPerWeek
        self.isActive = isActive
        self.createdAt = createdAt
        self.effectiveFrom = effectiveFrom
        self.sortOrder = sortOrder
        self.targetValue = targetValue
        self.unit = unit
    }
}

/// One logged session. A row exists only for a day with a session, and the unique index allows
/// one per goal per day; undo deletes the row. The week's progress is counted from these rows.
public struct WeeklyGoalEntryEntity: Equatable, Sendable {
    public var id: Int
    public var goalId: Int
    /// ISO local date, e.g. 2026-11-25.
    public var date: String
    public var completedAt: Int

    public init(id: Int = 0, goalId: Int, date: String, completedAt: Int) {
        self.id = id
        self.goalId = goalId
        self.date = date
        self.completedAt = completedAt
    }
}

// MARK: - Rows

/// A row of one table, read by column name. Internal: the store's engine is not part of the API.
protocol StoredRow: Sendable {
    init(row: Row)
}

extension StoredRow {
    static func fetchAll(_ db: Database, _ sql: String, _ arguments: StatementArguments = StatementArguments()) throws -> [Self] {
        try Row.fetchAll(db, sql: sql, arguments: arguments).map(Self.init(row:))
    }

    static func fetchOne(_ db: Database, _ sql: String, _ arguments: StatementArguments = StatementArguments()) throws -> Self? {
        try Row.fetchOne(db, sql: sql, arguments: arguments).map(Self.init(row:))
    }
}

/// An auto-generated id of 0 means "not set", as in Room: the store picks the next one.
func autoId(_ id: Int) -> Int? { id == 0 ? nil : id }

extension HabitEntity: StoredRow {
    init(row: Row) {
        self.init(
            id: row["id"], title: row["title"], iconKey: row["iconKey"],
            // Only the two names below are ever written.
            proofType: ProofType(rawValue: row["proofType"]) ?? .manual,
            targetValue: row["targetValue"], unit: row["unit"], sortOrder: row["sortOrder"],
            isActive: row["isActive"], createdAt: row["createdAt"]
        )
    }
}

extension HabitEntryEntity: StoredRow {
    init(row: Row) {
        self.init(
            id: row["id"], habitId: row["habitId"], date: row["date"], progressValue: row["progressValue"],
            completedAt: row["completedAt"], photoPath: row["photoPath"]
        )
    }
}

extension DayRecordEntity: StoredRow {
    init(row: Row) {
        self.init(
            date: row["date"], habitsDone: row["habitsDone"], habitsTotal: row["habitsTotal"],
            breaksUsed: row["breaksUsed"], unprotected: row["unprotected"], broken: row["broken"],
            writtenOff: row["writtenOff"], countedForStreak: row["countedForStreak"],
            shieldConsumed: row["shieldConsumed"], levelEnd: row["levelEnd"], formId: row["formId"],
            streakEnd: row["streakEnd"], finalized: row["finalized"], weeklyDue: row["weeklyDue"],
            weeklyDone: row["weeklyDone"], weeklyMissed: row["weeklyMissed"]
        )
    }
}

extension LockBreakEntity: StoredRow {
    init(row: Row) {
        self.init(
            id: row["id"], timestamp: row["timestamp"], unlockedUntil: row["unlockedUntil"], date: row["date"],
            levelCost: row["levelCost"], overCap: row["overCap"]
        )
    }
}

extension ProtectionGapEntity: StoredRow {
    init(row: Row) {
        self.init(
            id: row["id"], date: row["date"], startMillis: row["startMillis"], endMillis: row["endMillis"],
            reason: row["reason"]
        )
    }
}

extension GalleryEntryEntity: StoredRow {
    init(row: Row) {
        self.init(
            id: row["id"], formId: row["formId"], unlockedDate: row["unlockedDate"],
            streakAtUnlock: row["streakAtUnlock"], seen: row["seen"]
        )
    }
}

extension WeeklyGoalEntity: StoredRow {
    init(row: Row) {
        self.init(
            id: row["id"], title: row["title"], iconKey: row["iconKey"], daysPerWeek: row["daysPerWeek"],
            isActive: row["isActive"], createdAt: row["createdAt"], effectiveFrom: row["effectiveFrom"],
            sortOrder: row["sortOrder"], targetValue: row["targetValue"], unit: row["unit"]
        )
    }
}

extension WeeklyGoalEntryEntity: StoredRow {
    init(row: Row) {
        self.init(id: row["id"], goalId: row["goalId"], date: row["date"], completedAt: row["completedAt"])
    }
}
