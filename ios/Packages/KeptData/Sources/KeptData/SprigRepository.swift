// Port of core/data/SprigRepository.kt.

internal import GRDB
import KeptCore

public struct GalleryCard: Equatable, Sendable {
    public var id: Int
    public var form: SprigForm
    public var unlockedDate: LocalDate
    public var streakAtUnlock: Int
    public var seen: Bool

    public init(id: Int, form: SprigForm, unlockedDate: LocalDate, streakAtUnlock: Int, seen: Bool) {
        self.id = id
        self.form = form
        self.unlockedDate = unlockedDate
        self.streakAtUnlock = streakAtUnlock
        self.seen = seen
    }
}

public struct SprigRepository: Sendable {
    let database: KeptDatabase
    private let time: TimeSource

    public init(prefs: KeptPreferences, galleryDao: GalleryDao, dayDao: DayRecordDao, time: TimeSource) {
        database = .shared(prefs.database, galleryDao.database, dayDao.database)
        self.time = time
    }

    public func state() -> AsyncStream<SprigState> {
        database.observe { try KeptPreferences.currentSprig($0) }
    }

    public func current() async throws -> SprigState {
        try await database.read { try KeptPreferences.currentSprig($0) }
    }

    public func gallery() -> AsyncStream<[GalleryCard]> {
        database.observe { try GalleryDao.all($0).compactMap(Self.card) }
    }

    public func unseenUnlocks() -> AsyncStream<[GalleryCard]> {
        database.observe { try GalleryDao.unseen($0).compactMap(Self.card) }
    }

    /// Nil only for a row whose date cannot be read, which nothing here writes.
    private static func card(_ e: GalleryEntryEntity) -> GalleryCard? {
        guard let date = LocalDate.parse(e.unlockedDate) else { return nil }
        return GalleryCard(id: e.id, form: SprigForm.fromId(e.formId), unlockedDate: date, streakAtUnlock: e.streakAtUnlock, seen: e.seen)
    }

    public func markSeen(_ id: Int) async throws {
        try await database.write { try $0.execute(sql: "UPDATE gallery SET seen = 1 WHERE id = ?", arguments: [id]) }
    }

    public func markAllSeen() async throws {
        try await database.write { try $0.execute(sql: "UPDATE gallery SET seen = 1") }
    }

    /// `weeklyKept` is false while a weekly goal's must-do session of today is not logged in time
    /// (story #176): the habits alone do not finish such a day, so they earn no level yet.
    public func onHabitEvent(event: HabitEvent, weeklyKept: Bool = true) async throws {
        try await database.write { try onHabitEvent($0, event: event, weeklyKept: weeklyKept) }
    }

    /// A must-do session finished the day in time (story #176): the day's level, once, as when
    /// the last habit does it.
    public func onDayKeptByWeeklySession() async throws {
        try await database.write { try onDayKeptByWeeklySession($0) }
    }

    /// A must-do session was undone: the day is open again, so its level goes back if it gave one.
    public func onWeeklySessionUndone() async throws {
        try await database.write { try onWeeklySessionUndone($0) }
    }

    public func onLockBreak() async throws {
        try await database.write { try onLockBreak($0) }
    }

    public func write(_ state: SprigState) async throws {
        try await database.write { try KeptPreferences.updateSprig($0) { _ in state } }
    }

    public func update(_ block: @Sendable (SprigState) -> SprigState) async throws {
        try await database.write { try KeptPreferences.updateSprig($0, block) }
    }

    public func insertUnlock(form: SprigForm, date: LocalDate, streak: Int, seen: Bool = false) async throws {
        try await database.write { try insertUnlock($0, form: form, date: date, streak: streak, seen: seen) }
    }

    // MARK: - Inside a transaction

    func onHabitEvent(_ db: Database, event: HabitEvent, weeklyKept: Bool) throws {
        let date = time.todayKey()
        switch event {
        // A day finished after the give-up time counts for nothing, so it earns no level
        // either. The grant is recorded against the date (issue #7).
        case let .completed(event):
            try KeptPreferences.updateSprig(db) { s in
                LevelRules.grantForDay(state: s, today: date, allDoneOnTime: event.allDoneNow && event.beforeDue && weeklyKept)
            }
        // Only a recorded grant can be taken back, so moving the give-up time during the day
        // cannot make the refund wrong in either direction.
        case .undone:
            try KeptPreferences.updateSprig(db) { s in LevelRules.revokeForDay(state: s, today: date) }
        }
    }

    func onDayKeptByWeeklySession(_ db: Database) throws {
        let date = time.todayKey()
        try KeptPreferences.updateSprig(db) { s in LevelRules.grantForDay(state: s, today: date, allDoneOnTime: true) }
    }

    func onWeeklySessionUndone(_ db: Database) throws {
        let date = time.todayKey()
        try KeptPreferences.updateSprig(db) { s in LevelRules.revokeForDay(state: s, today: date) }
    }

    func onLockBreak(_ db: Database) throws {
        try KeptPreferences.updateSprig(db) { s in
            var broken = s
            broken.level = LevelRules.down(s.level)
            broken.wilted = true
            return broken
        }
    }

    func insertUnlock(_ db: Database, form: SprigForm, date: LocalDate, streak: Int, seen: Bool) throws {
        _ = try GalleryDao.insert(db, GalleryEntryEntity(formId: form.id, unlockedDate: date.description, streakAtUnlock: streak, seen: seen))
    }
}
