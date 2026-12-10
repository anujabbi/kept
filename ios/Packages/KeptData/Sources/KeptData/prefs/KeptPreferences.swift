// Port of core/data/prefs/KeptPreferences.kt.

import Foundation
internal import GRDB
import KeptCore

public struct Settings: Equatable, Sendable {
    public var onboardingDone: Bool
    public var onboardingStep: Int
    public var lockFromMinute: Int
    public var dueMinute: Int
    public var breakDurationMin: Int
    public var firstUseDate: LocalDate?
    public var remindersEnabled: Bool
    public var seeded: Bool
    public var pendingRecapDate: String?
    /// ISO date of a day that was finished on time and has not had its celebration shown yet
    /// (issue #9). Stored rather than raised as an in-memory event so a day finished from a
    /// notification action, with no process alive to see it, still celebrates on next open.
    public var celebrationPendingDate: String?
    /// ISO date the "Promise kept" moment last played, in KEPT or on the lock screen (issue #130).
    /// It plays once per day across both: see `MomentRules`.
    public var celebrationShownDate: String?
    /// "Send anonymous usage data" (issue #10). On by default; off mutes the analytics gate.
    /// Stored here rather than read back from the SDK so the Settings switch has a stream to
    /// follow and so the preference survives a build with no project token.
    public var analyticsEnabled: Bool
    /// True from "Start today" until Home has shown its one-time "you're all set" card (issue #41).
    /// An absent key reads as false.
    public var firstLandingPending: Bool
    /// Night lockdown (issue #164): apps lock from `nightFromMinute` until `nightUntilMinute` every
    /// night, habits done or not. Off for a new install (an absent key reads as off); midnight is
    /// minute 0.
    public var nightLockEnabled: Bool
    public var nightFromMinute: Int
    public var nightUntilMinute: Int
    /// The exceptions to the default-deny lock, as iPhone holds them: one encoded
    /// `FamilyActivitySelection`, opaque here (the lock package encodes and decodes it), or nil
    /// for none. Android keeps a row per app in `allowed_apps` instead.
    public var exceptionsSelection: Data?
    /// How many apps, categories and sites the selection names: what Settings shows.
    public var exceptionsCount: Int

    public init(
        onboardingDone: Bool = false,
        onboardingStep: Int = 0,
        lockFromMinute: Int = 7 * 60,
        dueMinute: Int = 21 * 60,
        breakDurationMin: Int = 30,
        firstUseDate: LocalDate? = nil,
        remindersEnabled: Bool = true,
        seeded: Bool = false,
        pendingRecapDate: String? = nil,
        celebrationPendingDate: String? = nil,
        celebrationShownDate: String? = nil,
        analyticsEnabled: Bool = true,
        firstLandingPending: Bool = false,
        nightLockEnabled: Bool = false,
        nightFromMinute: Int = NightWindow.defaultFrom,
        nightUntilMinute: Int = NightWindow.defaultUntil,
        exceptionsSelection: Data? = nil,
        exceptionsCount: Int = 0
    ) {
        self.onboardingDone = onboardingDone
        self.onboardingStep = onboardingStep
        self.lockFromMinute = lockFromMinute
        self.dueMinute = dueMinute
        self.breakDurationMin = breakDurationMin
        self.firstUseDate = firstUseDate
        self.remindersEnabled = remindersEnabled
        self.seeded = seeded
        self.pendingRecapDate = pendingRecapDate
        self.celebrationPendingDate = celebrationPendingDate
        self.celebrationShownDate = celebrationShownDate
        self.analyticsEnabled = analyticsEnabled
        self.firstLandingPending = firstLandingPending
        self.nightLockEnabled = nightLockEnabled
        self.nightFromMinute = nightFromMinute
        self.nightUntilMinute = nightUntilMinute
        self.exceptionsSelection = exceptionsSelection
        self.exceptionsCount = exceptionsCount
    }
}

/// The settings, Sprig's state and the few other values Android keeps in DataStore, as rows of the
/// store's `preferences` table under the same keys. Every read-then-write here is one transaction,
/// so it is safe against another process writing at the same moment.
public struct KeptPreferences: Sendable {
    let database: KeptDatabase

    public init(database: KeptDatabase) {
        self.database = database
    }

    private enum K {
        static let onboardingDone = "onboarding_done"
        static let onboardingStep = "onboarding_step"
        static let lockFrom = "lock_from_minute"
        static let due = "due_minute"
        static let breakMin = "break_duration_min"
        static let firstUse = "first_use_date"
        static let reminders = "reminders_enabled"
        static let seeded = "seeded"
        static let pendingRecap = "pending_recap_date"
        static let pendingCelebration = "pending_celebration_date"
        static let shownCelebration = "shown_celebration_date"
        static let analytics = "analytics_enabled"
        static let firstLandingPending = "first_landing_pending"
        static let nightEnabled = "night_lock_enabled"
        static let nightFrom = "night_from_minute"
        static let nightUntil = "night_until_minute"
        static let mustDoNotified = "weekly_must_do_notified"
        static let reviewAsked = "review_moments_asked"
        static let installMarked = "install_marked"

        static let level = "sprig_level"
        static let streak = "sprig_streak"
        static let bestStreak = "sprig_best_streak"
        static let shield = "sprig_shield"
        static let shieldWeek = "sprig_shield_week"
        static let lastRollover = "sprig_last_rollover"
        static let wilted = "sprig_wilted"
        static let levelGranted = "sprig_level_granted_date"

        static let exceptionsSelection = "exceptions_selection"
        static let exceptionsCount = "exceptions_count"

        static let settings = [
            onboardingDone, onboardingStep, lockFrom, due, breakMin, firstUse, reminders, seeded, pendingRecap,
            pendingCelebration, shownCelebration, analytics, firstLandingPending, nightEnabled, nightFrom, nightUntil,
            exceptionsSelection, exceptionsCount,
        ]
        static let sprig = [level, streak, bestStreak, shield, shieldWeek, lastRollover, wilted, levelGranted]
    }

    // MARK: - Streams and one-shot reads

    public func settings() -> AsyncStream<Settings> {
        database.observe { try Self.currentSettings($0) }
    }

    public func sprigState() -> AsyncStream<SprigState> {
        database.observe { try Self.currentSprig($0) }
    }

    public func currentSettings() async throws -> Settings {
        try await database.read { try Self.currentSettings($0) }
    }

    public func currentSprig() async throws -> SprigState {
        try await database.read { try Self.currentSprig($0) }
    }

    // MARK: - Writes

    public func updateSettings(_ block: @Sendable (Settings) -> Settings) async throws {
        try await database.write { try Self.updateSettings($0, block) }
    }

    /// Takes the pending recap for the caller: its date, and nothing is pending any more, or nil
    /// when there was none. Read and cleared in one transaction, so the answer is what is stored
    /// now and each rollover's recap is handed out once (issue #188).
    public func claimPendingRecap() async throws -> String? {
        try await database.write { db in
            let date = try Self.values(db, [K.pendingRecap])[K.pendingRecap].flatMap(String.fromDatabaseValue)
            try Self.set(db, K.pendingRecap, nil)
            return date
        }
    }

    public func updateSprig(_ block: @Sendable (SprigState) -> SprigState) async throws {
        try await database.write { try Self.updateSprig($0, block) }
    }

    /// Wipes everything: "Start fresh" after a restore (#319, `LocalDataWiper`), and tests.
    public func clearAll() async throws {
        try await database.write { try $0.execute(sql: "DELETE FROM preferences") }
    }

    /// The moments that have already asked the App Store for a review (#270, `ReviewPrompt` keys).
    /// Not part of `Settings`: nothing shows it.
    public func reviewMomentsAsked() async throws -> Set<String> {
        try await database.read { try Self.reviewMoments($0) }
    }

    /// Marks `moment` as asked; true only for the call that marked it, so two callers cannot both ask.
    public func claimReviewMoment(_ moment: String) async throws -> Bool {
        try await database.write { db in
            var asked = try Self.reviewMoments(db)
            guard asked.insert(moment).inserted else { return false }
            try Self.set(db, K.reviewAsked, asked.sorted().joined(separator: "\n"))
            return true
        }
    }

    /// Whether a build that leaves an install mark has adopted this store (`RestoreGate`). It is
    /// part of the store, so it travels with a backup, which the mark itself never does.
    public func installMarked() async throws -> Bool {
        try await database.read { try Self.bool(Self.values($0, [K.installMarked]), K.installMarked) ?? false }
    }

    public func setInstallMarked() async throws {
        try await database.write { try Self.set($0, K.installMarked, true) }
    }

    /// The must-do notification's once-a-day marks (issue #165): weekly goal id to the ISO date it
    /// was last posted for. Stored, not kept in memory, so a restart of the process in the middle
    /// of a must-do day does not post it a second time. Not part of `Settings`: nothing shows it.
    public func mustDoNotified() async throws -> [Int: String] {
        try await database.read { try Self.mustDoMarks($0) }
    }

    /// Records that `goalId`'s notification was posted for `date`; marks for other dates are dropped.
    public func markMustDoNotified(goalId: Int, date: String) async throws {
        try await database.write { db in
            var kept = try Self.mustDoMarks(db).filter { $0.value == date }
            kept[goalId] = date
            let stored = kept.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "\n")
            try Self.set(db, K.mustDoNotified, stored)
        }
    }

    // MARK: - Inside a transaction

    static func currentSettings(_ db: Database) throws -> Settings {
        let p = try values(db, K.settings)
        return Settings(
            onboardingDone: bool(p, K.onboardingDone) ?? false,
            onboardingStep: int(p, K.onboardingStep) ?? 0,
            lockFromMinute: int(p, K.lockFrom) ?? (7 * 60),
            dueMinute: int(p, K.due) ?? (21 * 60),
            breakDurationMin: int(p, K.breakMin) ?? 30,
            firstUseDate: string(p, K.firstUse).flatMap(LocalDate.parse),
            remindersEnabled: bool(p, K.reminders) ?? true,
            seeded: bool(p, K.seeded) ?? false,
            pendingRecapDate: string(p, K.pendingRecap),
            celebrationPendingDate: string(p, K.pendingCelebration),
            celebrationShownDate: string(p, K.shownCelebration),
            analyticsEnabled: bool(p, K.analytics) ?? true,
            firstLandingPending: bool(p, K.firstLandingPending) ?? false,
            nightLockEnabled: bool(p, K.nightEnabled) ?? false,
            nightFromMinute: int(p, K.nightFrom) ?? NightWindow.defaultFrom,
            nightUntilMinute: int(p, K.nightUntil) ?? NightWindow.defaultUntil,
            exceptionsSelection: p[K.exceptionsSelection].flatMap(Data.fromDatabaseValue),
            exceptionsCount: int(p, K.exceptionsCount) ?? 0
        )
    }

    static func currentSprig(_ db: Database) throws -> SprigState {
        let p = try values(db, K.sprig)
        return SprigState(
            level: int(p, K.level) ?? 1,
            streakDays: int(p, K.streak) ?? 0,
            bestStreak: int(p, K.bestStreak) ?? 0,
            shieldAvailable: bool(p, K.shield) ?? true,
            shieldWeekKey: string(p, K.shieldWeek) ?? "",
            lastRolloverDate: string(p, K.lastRollover).flatMap(LocalDate.parse),
            wilted: bool(p, K.wilted) ?? false,
            levelGrantedDate: string(p, K.levelGranted)
        )
    }

    /// Only the values `block` changed are written, so an update of one setting does not write
    /// the exceptions selection back as well.
    static func updateSettings(_ db: Database, _ block: (Settings) -> Settings) throws {
        let old = try currentSettings(db)
        let n = block(old)
        func put<V: Equatable & DatabaseValueConvertible>(_ key: String, _ value: KeyPath<Settings, V>) throws {
            if n[keyPath: value] != old[keyPath: value] { try set(db, key, n[keyPath: value]) }
        }
        func put<V: Equatable & DatabaseValueConvertible>(_ key: String, _ value: KeyPath<Settings, V?>) throws {
            if n[keyPath: value] != old[keyPath: value] { try set(db, key, n[keyPath: value]) }
        }
        try put(K.onboardingDone, \.onboardingDone)
        try put(K.onboardingStep, \.onboardingStep)
        try put(K.lockFrom, \.lockFromMinute)
        try put(K.due, \.dueMinute)
        try put(K.breakMin, \.breakDurationMin)
        // As on Android, a first-use date is set and never cleared.
        if let firstUse = n.firstUseDate, firstUse != old.firstUseDate { try set(db, K.firstUse, firstUse.description) }
        try put(K.reminders, \.remindersEnabled)
        try put(K.seeded, \.seeded)
        try put(K.pendingRecap, \.pendingRecapDate)
        try put(K.pendingCelebration, \.celebrationPendingDate)
        try put(K.shownCelebration, \.celebrationShownDate)
        try put(K.analytics, \.analyticsEnabled)
        try put(K.firstLandingPending, \.firstLandingPending)
        try put(K.nightEnabled, \.nightLockEnabled)
        try put(K.nightFrom, \.nightFromMinute)
        try put(K.nightUntil, \.nightUntilMinute)
        try put(K.exceptionsSelection, \.exceptionsSelection)
        try put(K.exceptionsCount, \.exceptionsCount)
    }

    static func updateSprig(_ db: Database, _ block: (SprigState) -> SprigState) throws {
        let old = try currentSprig(db)
        let n = block(old)
        if n == old { return }
        try set(db, K.level, n.level)
        try set(db, K.streak, n.streakDays)
        try set(db, K.bestStreak, n.bestStreak)
        try set(db, K.shield, n.shieldAvailable)
        try set(db, K.shieldWeek, n.shieldWeekKey)
        try set(db, K.lastRollover, n.lastRolloverDate?.description)
        try set(db, K.wilted, n.wilted)
        try set(db, K.levelGranted, n.levelGrantedDate)
    }

    private static func reviewMoments(_ db: Database) throws -> Set<String> {
        let stored = try string(values(db, [K.reviewAsked]), K.reviewAsked) ?? ""
        return Set(stored.split(separator: "\n").map(String.init))
    }

    private static func mustDoMarks(_ db: Database) throws -> [Int: String] {
        let stored = try values(db, [K.mustDoNotified])[K.mustDoNotified].flatMap(String.fromDatabaseValue) ?? ""
        var marks: [Int: String] = [:]
        for entry in stored.split(separator: "\n") {
            // "12=2026-11-25": the id before the first "=", the date after it.
            let parts = entry.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard let id = Int(parts[0]) else { continue }
            marks[id] = parts.count > 1 ? String(parts[1]) : String(entry)
        }
        return marks
    }

    // MARK: - The key-value table

    private static func values(_ db: Database, _ keys: [String]) throws -> [String: DatabaseValue] {
        let marks = databaseQuestionMarks(count: keys.count)
        let rows = try Row.fetchAll(db, sql: "SELECT key, value FROM preferences WHERE key IN (\(marks))", arguments: StatementArguments(keys))
        var values: [String: DatabaseValue] = [:]
        for row in rows { values[row["key"]] = row["value"] }
        return values
    }

    /// Stores `value` under `key`, or removes the key for nil.
    private static func set(_ db: Database, _ key: String, _ value: (any DatabaseValueConvertible)?) throws {
        guard let value else {
            try db.execute(sql: "DELETE FROM preferences WHERE key = ?", arguments: [key])
            return
        }
        try db.execute(
            sql: "INSERT INTO preferences (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
            arguments: [key, value]
        )
    }

    private static func bool(_ p: [String: DatabaseValue], _ key: String) -> Bool? { p[key].flatMap(Bool.fromDatabaseValue) }
    private static func int(_ p: [String: DatabaseValue], _ key: String) -> Int? { p[key].flatMap(Int.fromDatabaseValue) }
    private static func string(_ p: [String: DatabaseValue], _ key: String) -> String? { p[key].flatMap(String.fromDatabaseValue) }
}
