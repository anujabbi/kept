import Foundation
import KeptAccount
import KeptCore
import KeptData
import Testing

/// Port of the three tests of `SupabaseAccountRepositoryTest` that need the habit store, which
/// KeptAccount's own tests cannot reach (the rest of that file is ported there): signing in,
/// signing out and deleting the account leave every habit row and every stored setting as they
/// were (#193 item 7, #194 item 5, #195 item 7).
///
/// Android compares the rows of its Room database and reads the settings back from DataStore. The
/// iPhone keeps both in one file, so the rows compared here include the `preferences` table, read
/// from the file by SQLite on a connection of its own.
struct SupabaseAccountRepositoryTests {
    /// Every table of the store: Android's (less `allowed_apps`, which the iPhone does not have)
    /// and the one that holds what Android keeps in DataStore.
    private static let tables = [
        "habits", "habit_entries", "day_records", "weekly_goals", "weekly_goal_entries", "gallery", "lock_breaks", "protection_gaps", "preferences",
    ]

    /// A store on disk with one habit and two settings changed, and what it holds.
    private final class World {
        let folder: URL
        let url: URL
        let graph: KeptGraph

        init() async throws {
            folder = FileManager.default.temporaryDirectory.appendingPathComponent("kept-account-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            url = folder.appendingPathComponent(KeptDatabase.fileName)
            graph = KeptGraph(database: try .open(at: url))
            try await graph.prefs.clearAll()
            _ = try await graph.habits.addHabitWithinLimit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 10, unit: "pages")
            try await graph.prefs.updateSettings { settings in
                var changed = settings
                changed.lockFromMinute = 8 * 60
                changed.analyticsEnabled = false
                return changed
            }
        }

        deinit { try? FileManager.default.removeItem(at: folder) }

        func tables() throws -> [String: [String]] { try storedRows(at: url, tables: SupabaseAccountRepositoryTests.tables) }
        func settings() async throws -> KeptData.Settings { try await graph.prefs.currentSettings() }

        func habitTitles() async -> [String]? {
            for await habits in graph.habits.observeHabits() { return habits.map(\.title) }
            return nil
        }
    }

    private func repo(_ client: FakeSupabase) -> SupabaseAccountRepository {
        SupabaseAccountRepository(client: client, tokens: GoogleToken(), appleTokens: NoAppleSheet(), nonce: { Nonce.of("raw-nonce") })
    }

    /// Waits until the stored session has been read.
    private func settled(_ r: any AccountRepository) async -> AccountState? {
        await firstAccountState(r) { $0 != .restoring }
    }

    private func isSignedIn(_ state: AccountState?) -> Bool {
        if case .signedIn = state { true } else { false }
    }

    /// The state follows the session a moment later; waits for it to read signed out.
    private func awaitSignedOut(_ r: any AccountRepository) async {
        let state = await firstAccountState(r) { $0 == .signedOut } ?? r.current
        #expect(state == .signedOut)
    }

    /// Item 7: every row of the habit database and every stored setting are the same after signing in.
    @Test func signingInLeavesHabitsAndPreferencesUntouched() async throws {
        let world = try await World()
        let tablesBefore = try world.tables()
        let settingsBefore = try await world.settings()
        #expect(tablesBefore["habits"]?.count == 1 && tablesBefore["preferences"]?.isEmpty == false)

        #expect(await repo(FakeSupabase()).signInWithGoogle() == .success)

        #expect(try world.tables() == tablesBefore)
        #expect(try await world.settings() == settingsBefore)
        #expect(await world.habitTitles() == ["Read"])
    }

    /// Item 5: sign out leaves every habit row and setting as it was, and makes auth calls only.
    @Test func signingOutLeavesHabitsAndPreferencesUntouched() async throws {
        let world = try await World()
        let tablesBefore = try world.tables()
        let settingsBefore = try await world.settings()
        let client = FakeSupabase(stored: FakeSupabase.sam)
        let r = repo(client)
        #expect(isSignedIn(await settled(r)))

        await r.signOut()

        await awaitSignedOut(r)
        #expect(try world.tables() == tablesBefore)
        #expect(try await world.settings() == settingsBefore)
        #expect(await world.habitTitles() == ["Read"])
        #expect(!client.sent.isEmpty)
        for call in client.sent { #expect(call.isAuth, "\(call) is not an auth call") }
    }

    /// Item 7: every habit row and setting are the same after a delete, whether it worked or failed.
    @Test func deletingLeavesHabitsAndPreferencesUntouched() async throws {
        let world = try await World()
        let tablesBefore = try world.tables()
        let settingsBefore = try await world.settings()

        let failing = repo(FakeSupabase(stored: FakeSupabase.sam, rpcStatus: 500))
        #expect(isSignedIn(await settled(failing)))
        let failed = await failing.deleteAccount()
        if case .failed = failed {} else { Issue.record("\(failed) is not a failure") }
        #expect(try world.tables() == tablesBefore)
        #expect(try await world.settings() == settingsBefore)

        let r = repo(FakeSupabase(stored: FakeSupabase.sam))
        #expect(isSignedIn(await settled(r)))
        #expect(await r.deleteAccount() == .success)
        await awaitSignedOut(r)
        #expect(try world.tables() == tablesBefore)
        #expect(try await world.settings() == settingsBefore)
        #expect(await world.habitTitles() == ["Read"])
    }
}
