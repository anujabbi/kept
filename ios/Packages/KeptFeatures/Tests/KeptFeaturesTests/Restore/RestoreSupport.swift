import Foundation
import KeptAccount
import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// What a backup brings back onto an iPhone (#319): a store that another install marked, here on
/// an install that has left no mark of its own yet, with a finished onboarding, habits, a streak,
/// Sprigs, a proof photo and a sign-in. Real in-memory store, real preferences, a real gate and a
/// real wiper; the lock, the reminders and the account record what they are asked.
@MainActor
final class RestoredPhone {
    static let today = LocalDate(2026, 12, 7)

    let clock: TestClock
    let seams = SettingsSeams()
    let accounts = SettingsFakeAccounts(.signedIn(email: "sam.rivera@gmail.com", displayName: "Sam Rivera"))
    let analytics = RecordingAnalytics()
    let deps: Dependencies
    /// This install's container: the mark goes here, and the proof photos are under it.
    let container: URL

    var gate: RestoreGate { deps.restoreGate }
    var proof: URL { container.appendingPathComponent(ProofFiles.folder, isDirectory: true) }

    /// Where the data on this phone came from.
    enum Origin {
        /// A backup made on another install brought it here.
        case restored
        /// This install made it.
        case thisInstall
        /// This install made it with a build that left no mark, and has just been updated.
        case beforeTheMark
    }

    init(_ origin: Origin = .restored, habits: [String] = ["Exercise", "Read"], onboardingDone: Bool = true) async throws {
        clock = TestClock(Self.today.atTime(9, 0).toInstant(zone: .gmt))
        let graph = KeptGraph(database: try .inMemory(), time: clock.time)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("restored-\(UUID().uuidString)", isDirectory: true)
        container = root.appendingPathComponent("this phone", isDirectory: true)
        let gate = RestoreGate(directory: container, prefs: graph.prefs)
        let accounts = accounts
        deps = Dependencies(
            graph: graph, analytics: analytics, accounts: accounts, lockControl: seams, reminders: seams,
            restoreGate: gate,
            wiper: LocalDataWiper(database: graph.database, prefs: graph.prefs, proofDirectory: container.appendingPathComponent(ProofFiles.folder, isDirectory: true)) {
                await accounts.clearOnPhone()
            }
        )

        for (index, title) in habits.enumerated() {
            _ = try await graph.database.habitDao().insert(
                HabitEntity(title: title, iconKey: index == 0 ? "run" : "book", proofType: .manual, targetValue: 1, unit: "times", sortOrder: index, createdAt: 0)
            )
        }
        for day in 1...3 {
            _ = try await graph.database.galleryDao().insert(GalleryEntryEntity(formId: 1, unlockedDate: "2026-12-0\(day)", streakAtUnlock: 3))
        }
        // Days not yet rolled over, so a rollover that runs can be seen.
        let firstUse = Self.today.minusDays(3)
        try await graph.prefs.updateSettings { var s = $0; s.onboardingDone = onboardingDone; s.firstUseDate = firstUse; return s }
        try await graph.prefs.updateSprig { var s = $0; s.streakDays = 12; return s }
        try Data("photo".utf8).write(to: try ProofFiles.directory(in: container).appendingPathComponent("a.jpg"))

        switch origin {
        // The install the data was made on left its mark there; the mark did not travel.
        case .restored: await RestoreGate(directory: root.appendingPathComponent("old phone", isDirectory: true), prefs: graph.prefs).adoptIfUnmarked()
        case .thisInstall: await gate.adoptIfUnmarked()
        case .beforeTheMark: break
        }
    }

    func activeHabits() async throws -> [String] { try await deps.graph.database.habitDao().active().map(\.title) }
    func sprigs() async throws -> Int { try await deps.graph.database.galleryDao().count() }
    func streak() async throws -> Int { try await deps.prefs.currentSprig().streakDays }
    func rolledOver() async throws -> LocalDate? { try await deps.prefs.currentSprig().lastRolloverDate }
    var proofKept: Bool { FileManager.default.fileExists(atPath: proof.appendingPathComponent("a.jpg").path) }
}

enum RestoreFixtures {
    /// The planner's mockup: two habits, a 12 day streak, three Sprigs.
    static let found = RestoreFound(habitNames: ["Exercise", "Read"], streakDays: 12, sprigs: 3)
    /// Ten habits of the longest names, which wrap; a long streak and many Sprigs.
    static let full = RestoreFound(
        habitNames: (1...10).map { "Practice guitar with friends \($0)" }, streakDays: 365, sprigs: 7
    )
    /// A finished onboarding with nothing else: no habits, no streak, no Sprigs.
    static let bare = RestoreFound(habitNames: [], streakDays: 0, sprigs: 0)
}

/// The question drawn as an Android screenshot test would draw it, and where its tagged views came out.
@MainActor
struct RestoreRender {
    let pixels: Pixels
    let tags: Tags

    static func draw(_ name: String, _ found: RestoreFound?, fontScale: Double = 1, screen: Screen = .phone) throws -> RestoreRender {
        let tags = Tags()
        let pixels = try Shot.page("ios_\(name)_font\(fontScale)", fontScale: fontScale, width: screen.widthPoints, height: screen.heightPoints) {
            RestoreContent(found: found, onStartFresh: {}, onRestore: {}).recording(tags)
        }
        return RestoreRender(pixels: pixels, tags: tags)
    }
}
