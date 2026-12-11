// Port of core/data/db/KeptDatabase.kt.

import Foundation
internal import GRDB
internal import notify
internal import SQLite3

/// The one SQLite store of KEPT: the tables Android keeps in Room and, in the `preferences` table,
/// what Android keeps in DataStore. The app and its lock extensions open the same file in the App
/// Group container, so a rollover run by the monitor extension with the app closed and a tick in
/// the app are transactions on one database.
///
/// The schema is Android's version 10 without what only Android needs (`allowed_apps`,
/// `day_records.lockedMillis`); Android's migrations 1 to 10 have no counterpart here.
public final class KeptDatabase: Sendable {
    /// Which process opens the shared file. Streams (`observe…()`, `settings()`, …) only see the
    /// writes of their own process, so an extension announces each change it commits and the app
    /// listens and refreshes its streams.
    public enum Role: Sendable {
        /// The app: a pool of connections, so the streams read while a write is under way, and it
        /// follows the changes an extension announces.
        case app
        /// An extension, which runs in a few megabytes: one connection with a small page cache,
        /// and it announces its changes to the app.
        case appExtension
    }

    public enum OpenError: Error, Equatable {
        /// The build is not provisioned for the App Group, so there is no shared container.
        case noSharedContainer
        /// The file was written by a newer version of KEPT than this one.
        case newerSchema
    }

    /// The file's name in the App Group container, as on Android.
    public static let fileName = "kept.db"

    let writer: any DatabaseWriter
    private let listener: ChangeListener?

    private init(writer: any DatabaseWriter, listener: ChangeListener? = nil) {
        self.writer = writer
        self.listener = listener
    }

    // MARK: - Opening

    /// Where the shared store lives, or nil when the build is not provisioned for the App Group.
    public static var sharedURL: URL? { AppGroup.containerURL?.appendingPathComponent(fileName) }

    /// Opens the store in the App Group container, creating it on first use.
    public static func openShared(role: Role) throws -> KeptDatabase {
        guard let url = sharedURL else { throw OpenError.noSharedContainer }
        return try open(at: url, role: role, changeName: "\(AppGroup.id).db-changed")
    }

    /// Opens the store at `url` in WAL mode, creating it on first use. Several processes may do
    /// this at once, so the opening itself is coordinated.
    public static func open(at url: URL, role: Role = .app) throws -> KeptDatabase {
        try open(at: url, role: role, changeName: changeNotificationName(for: url))
    }

    /// `changeName` is the Darwin notification an extension posts after it commits a change, and
    /// the app listens for.
    private static func open(at url: URL, role: Role, changeName: String) throws -> KeptDatabase {
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinatorError: NSError?
        var opened: Result<KeptDatabase, Error>?
        coordinator.coordinate(writingItemAt: url, options: .forMerging, error: &coordinatorError) { url in
            opened = Result { try openFile(at: url, role: role, changeName: changeName) }
        }
        if let coordinatorError { throw coordinatorError }
        guard let opened else { throw CocoaError(.fileReadUnknown) }
        return try opened.get()
    }

    /// A store in memory, for tests and previews. Nothing is shared and nothing is kept.
    public static func inMemory() throws -> KeptDatabase {
        let queue = try DatabaseQueue()
        try migrator.migrate(queue)
        return KeptDatabase(writer: queue)
    }

    private static func openFile(at url: URL, role: Role, changeName: String) throws -> KeptDatabase {
        var configuration = Configuration()
        configuration.label = "kept"
        // Another process may be in the middle of a write; wait for it instead of failing.
        configuration.busyMode = .timeout(5)
        // The file lock a suspended process holds gets it killed (0xdead10cc): see `suspend()`.
        configuration.observesSuspensionNotifications = true
        configuration.journalMode = .wal
        configuration.prepareDatabase { db in
            if !db.configuration.readonly {
                // Keep the -wal and -shm files when the last connection closes, so a process
                // that opens the file read-only can always read it.
                var flag: CInt = 1
                let code = withUnsafeMutablePointer(to: &flag) { sqlite3_file_control(db.sqliteConnection, nil, SQLITE_FCNTL_PERSIST_WAL, $0) }
                guard code == SQLITE_OK else { throw DatabaseError(resultCode: ResultCode(rawValue: code)) }
            }
            if role == .appExtension {
                // At most 256 KiB of page cache.
                try db.execute(sql: "PRAGMA cache_size = -256")
            }
        }
        let writer: any DatabaseWriter = switch role {
        case .app: try DatabasePool(path: url.path, configuration: configuration)
        case .appExtension: try DatabaseQueue(path: url.path, configuration: configuration)
        }
        try migrator.migrate(writer)
        if try writer.read(migrator.hasBeenSuperseded) { throw OpenError.newerSchema }

        switch role {
        case .app:
            return KeptDatabase(writer: writer, listener: ChangeListener(name: changeName, writer: writer))
        case .appExtension:
            writer.add(transactionObserver: ChangeAnnouncer(name: changeName), extent: .databaseLifetime)
            return KeptDatabase(writer: writer)
        }
    }

    // MARK: - Schema

    private static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("1") { db in
            try db.execute(sql: """
                CREATE TABLE `habits` (`id` INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, `title` TEXT NOT NULL, `iconKey` TEXT NOT NULL, `proofType` TEXT NOT NULL, `targetValue` INTEGER NOT NULL, `unit` TEXT NOT NULL, `sortOrder` INTEGER NOT NULL, `isActive` INTEGER NOT NULL, `createdAt` INTEGER NOT NULL);

                CREATE TABLE `habit_entries` (`id` INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, `habitId` INTEGER NOT NULL, `date` TEXT NOT NULL, `progressValue` INTEGER NOT NULL, `completedAt` INTEGER, `photoPath` TEXT);
                CREATE UNIQUE INDEX `index_habit_entries_habitId_date` ON `habit_entries` (`habitId`, `date`);
                CREATE INDEX `index_habit_entries_date` ON `habit_entries` (`date`);

                CREATE TABLE `day_records` (`date` TEXT NOT NULL, `habitsDone` INTEGER NOT NULL, `habitsTotal` INTEGER NOT NULL, `breaksUsed` INTEGER NOT NULL, `unprotected` INTEGER NOT NULL, `broken` INTEGER NOT NULL, `writtenOff` INTEGER NOT NULL, `countedForStreak` INTEGER NOT NULL, `shieldConsumed` INTEGER NOT NULL, `levelEnd` INTEGER NOT NULL, `formId` INTEGER NOT NULL, `streakEnd` INTEGER NOT NULL, `finalized` INTEGER NOT NULL, `weeklyDue` INTEGER NOT NULL DEFAULT 0, `weeklyDone` INTEGER NOT NULL DEFAULT 0, `weeklyMissed` TEXT NOT NULL DEFAULT '', PRIMARY KEY(`date`));

                CREATE TABLE `lock_breaks` (`id` INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, `timestamp` INTEGER NOT NULL, `unlockedUntil` INTEGER NOT NULL, `date` TEXT NOT NULL, `levelCost` INTEGER NOT NULL, `overCap` INTEGER NOT NULL);
                CREATE INDEX `index_lock_breaks_timestamp` ON `lock_breaks` (`timestamp`);

                CREATE TABLE `protection_gaps` (`id` INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, `date` TEXT NOT NULL, `startMillis` INTEGER NOT NULL, `endMillis` INTEGER NOT NULL, `reason` TEXT NOT NULL);
                CREATE INDEX `index_protection_gaps_date` ON `protection_gaps` (`date`);

                CREATE TABLE `gallery` (`id` INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, `formId` INTEGER NOT NULL, `unlockedDate` TEXT NOT NULL, `streakAtUnlock` INTEGER NOT NULL, `seen` INTEGER NOT NULL);

                CREATE TABLE `weekly_goals` (`id` INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, `title` TEXT NOT NULL, `iconKey` TEXT NOT NULL, `daysPerWeek` INTEGER NOT NULL, `isActive` INTEGER NOT NULL, `createdAt` INTEGER NOT NULL, `effectiveFrom` TEXT NOT NULL, `sortOrder` INTEGER NOT NULL, `targetValue` INTEGER, `unit` TEXT);

                CREATE TABLE `weekly_goal_entries` (`id` INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, `goalId` INTEGER NOT NULL, `date` TEXT NOT NULL, `completedAt` INTEGER NOT NULL);
                CREATE UNIQUE INDEX `index_weekly_goal_entries_goalId_date` ON `weekly_goal_entries` (`goalId`, `date`);
                CREATE INDEX `index_weekly_goal_entries_date` ON `weekly_goal_entries` (`date`);

                -- What Android keeps in DataStore: one row per key, the value stored with its own type.
                -- An ordinary rowid table: SQLite reports no changes for a WITHOUT ROWID one, and
                -- the streams would never see a setting change.
                CREATE TABLE `preferences` (`key` TEXT NOT NULL PRIMARY KEY, `value`);
                """)
        }
        return migrator
    }

    // MARK: - Data access objects

    public func habitDao() -> HabitDao { HabitDao(database: self) }
    public func habitEntryDao() -> HabitEntryDao { HabitEntryDao(database: self) }
    public func dayRecordDao() -> DayRecordDao { DayRecordDao(database: self) }
    public func lockBreakDao() -> LockBreakDao { LockBreakDao(database: self) }
    public func protectionGapDao() -> ProtectionGapDao { ProtectionGapDao(database: self) }
    public func galleryDao() -> GalleryDao { GalleryDao(database: self) }
    public func weeklyGoalDao() -> WeeklyGoalDao { WeeklyGoalDao(database: self) }
    public func weeklyGoalEntryDao() -> WeeklyGoalEntryDao { WeeklyGoalEntryDao(database: self) }
    public func promiseDao() -> PromiseDao { PromiseDao(database: self) }

    // MARK: - Start fresh

    /// Every table Android keeps in Room, in creation order. `preferences` is not one of them:
    /// it stands in for DataStore, which `KeptPreferences.clearAll` wipes.
    static let tables = ["habits", "habit_entries", "day_records", "lock_breaks", "protection_gaps", "gallery", "weekly_goals", "weekly_goal_entries"]

    /// Room's `clearAllTables()`: every row of every table goes, in one transaction, and the row
    /// ids start over as in a new install. The preferences are left alone.
    public func clearAllTables() async throws {
        try await write { db in
            for table in Self.tables { try db.execute(sql: "DELETE FROM `\(table)`") }
            try db.execute(sql: "DELETE FROM sqlite_sequence")
        }
    }

    // MARK: - Suspension and other processes

    /// Call when the app is about to be suspended (it entered the background, or a background
    /// task is about to expire). Until `resume()`, writes fail with an error rather than take a
    /// file lock, which iOS kills a suspended process for holding. Reads go on working.
    public func suspend() {
        NotificationCenter.default.post(name: Database.suspendNotification, object: self)
    }

    /// Call when the app comes back to the foreground, and at the start of any background work
    /// that uses the store. Also refreshes the streams, in case an extension wrote meanwhile.
    public func resume() {
        NotificationCenter.default.post(name: Database.resumeNotification, object: self)
        refresh()
    }

    /// Makes every stream read its value again. For changes this process cannot see by itself:
    /// those another process made to the file.
    public func refresh() {
        Self.refresh(writer)
    }

    fileprivate static func refresh(_ writer: any DatabaseWriter) {
        writer.asyncWriteWithoutTransaction { db in
            // Fails while the store is suspended; `resume()` refreshes again.
            try? db.inTransaction {
                try db.notifyChanges(in: .fullDatabase)
                return .commit
            }
        }
    }

    /// The change notification for a file outside the App Group container: one name per file, so
    /// two stores (two tests) do not wake each other.
    private static func changeNotificationName(for url: URL) -> String {
        // FNV-1a of the path: stable across processes, unlike `hashValue`.
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in url.standardizedFileURL.path.utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3
        }
        return "\(AppGroup.id).db-changed.\(String(hash, radix: 16))"
    }

    // MARK: - Access for the rest of the package

    /// The one store behind a repository's parts. A repository takes its data access objects one
    /// by one, as on Android, and works on the store they share; parts of different stores are a
    /// mistake in how the graph was built.
    static func shared(_ databases: KeptDatabase...) -> KeptDatabase {
        precondition(databases.dropFirst().allSatisfy { $0 === databases[0] }, "the parts of a repository belong to different stores")
        return databases[0]
    }

    func read<T: Sendable>(_ value: @Sendable (Database) throws -> T) async throws -> T {
        try await writer.read(value)
    }

    /// One transaction: all of `updates` lands, or none of it.
    func write<T: Sendable>(_ updates: @Sendable (Database) throws -> T) async throws -> T {
        try await writer.write(updates)
    }

    /// What `fetch` reads now, and again after every change to the tables it read, without
    /// repeating a value that is equal to the one before it.
    func observe<T: Equatable & Sendable>(_ fetch: @escaping @Sendable (Database) throws -> T) -> AsyncStream<T> {
        let reader = writer
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task {
                var last: T?
                while !Task.isCancelled {
                    do {
                        let values = ValueObservation.tracking(fetch).values(in: reader, bufferingPolicy: .bufferingNewest(1))
                        for try await value in values where value != last {
                            last = value
                            continuation.yield(value)
                        }
                    } catch {
                        // A read can fail while the file is busy or the store is being suspended.
                        // The stream has no way to say so, and nothing upstream would start it
                        // again, so it starts itself again below.
                    }
                    try? await Task.sleep(for: .milliseconds(500))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// Posts a Darwin notification after every transaction that changed something. Only the writer
/// connection's serial queue calls it, so `changed` needs no lock.
private final class ChangeAnnouncer: TransactionObserver {
    private let name: String
    private var changed = false

    init(name: String) { self.name = name }

    func observes(eventsOfKind eventKind: DatabaseEventKind) -> Bool { true }

    func databaseDidChange(with event: DatabaseEvent) {
        changed = true
        stopObservingDatabaseChangesUntilNextTransaction()
    }

    func databaseDidCommit(_ db: Database) {
        guard changed else { return }
        changed = false
        notify_post(name)
    }

    func databaseDidRollback(_ db: Database) {
        changed = false
    }
}

/// Refreshes this process's streams when another process announces a change.
private final class ChangeListener: Sendable {
    private let token: Int32

    init(name: String, writer: any DatabaseWriter) {
        var token: Int32 = NOTIFY_TOKEN_INVALID
        notify_register_dispatch(name, &token, DispatchQueue.global(qos: .utility)) { _ in
            KeptDatabase.refresh(writer)
        }
        self.token = token
    }

    deinit {
        if token != NOTIFY_TOKEN_INVALID { notify_cancel(token) }
    }
}
