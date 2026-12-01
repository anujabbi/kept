import Foundation
import KeptAnalytics
import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

// What the Home and celebration tests share that is not in the Android fixtures: a store on a
// clock the test moves, a view model that is running, and a wait for something to come true.

/// Waits until `condition` holds. Nothing here depends on how long a step takes, only on what
/// happens in the end: the view models and the store answer on their own tasks.
///
/// It gives up after a number of looks, not after a time. The render tests hold the main actor for
/// seconds at a stretch, and with the whole suite running in parallel a clock would run out while
/// this test was only waiting its turn.
@MainActor
func eventually(_ what: String, sourceLocation: SourceLocation = #_sourceLocation, _ condition: () async throws -> Bool) async throws {
    for _ in 0..<6_000 {
        if try await condition() { return }
        try await Task.sleep(for: .milliseconds(5))
    }
    Issue.record("never happened: \(what)", sourceLocation: sourceLocation)
    throw EventuallyTimedOut()
}

struct EventuallyTimedOut: Error {}

/// An in-memory store with do-nothing services, on a clock the test moves (UTC).
@MainActor
final class TestStore {
    let clock: TestClock
    let deps: Dependencies
    let analytics = RecordingAnalytics()

    init(_ date: LocalDate, hour: Int = 12, minute: Int = 0, permissions: any PermissionsSource = FixedPermissions()) throws {
        clock = TestClock(date.atTime(hour, minute).toInstant(zone: .gmt))
        deps = Dependencies(graph: KeptGraph(database: try .inMemory(), time: clock.time), analytics: analytics, permissions: permissions)
    }

    func goTo(_ date: LocalDate, hour: Int = 12, minute: Int = 0) {
        clock.now = date.atTime(hour, minute).toInstant(zone: .gmt)
    }

    func settings() async throws -> KeptData.Settings { try await deps.prefs.currentSettings() }
}

/// A Home view model following its store, as the screen runs it.
@MainActor
final class RunningHome {
    let vm: HomeViewModel
    private let task: Task<Void, Never>

    init(_ deps: Dependencies) {
        let vm = HomeViewModel(deps: deps)
        self.vm = vm
        task = Task { await vm.run() }
    }

    var state: HomeUiState { vm.state }

    func stop() { task.cancel() }

    /// Waits for the state of `date`, as a Home opened on that day shows it.
    func loaded(on date: LocalDate) async throws {
        try await eventually("Home shows \(date)") { vm.state.loaded && vm.state.date == date }
    }
}

/// The screens an analytics client was told about, and the events.
final class RecordingAnalytics: Analytics, @unchecked Sendable {
    // Guarded by `lock`; the protocol is called from any thread.
    private let lock = NSLock()
    private var seenScreens: [String] = []
    private var seenEvents: [String] = []

    var screens: [String] { lock.withLock { seenScreens } }
    var events: [String] { lock.withLock { seenEvents } }

    var enabled: Bool { true }
    func capture(event: String, properties: [String: any AnalyticsValue]) { lock.withLock { seenEvents.append(event) } }
    func screen(name: String, properties: [String: any AnalyticsValue]) { lock.withLock { seenScreens.append(name) } }
    func register(key: String, value: any AnalyticsValue) {}
    func restore(_ enabled: Bool) {}
    func setEnabled(_ enabled: Bool) {}
}

/// Permissions a test can change while a screen is up.
final class ChangingPermissions: PermissionsSource, @unchecked Sendable {
    // Guarded by `lock`.
    private let lock = NSLock()
    private var kinds: Set<PermissionKind>

    init(granted: Set<PermissionKind>) { kinds = granted }

    var grantedKinds: Set<PermissionKind> {
        get { lock.withLock { kinds } }
        set { lock.withLock { kinds = newValue } }
    }

    func granted(_ kind: PermissionKind) async -> Bool { grantedKinds.contains(kind) }
    func request(_ kind: PermissionKind) async -> Bool { grantedKinds.contains(kind) }
}

/// What Home was asked to do.
@MainActor
final class HomeCalls {
    var completed: [Int] = []
    var undone: [Int] = []
    var photos: [Int] = []
    var permissions = 0
    var habits = 0
    var firstLanding = 0
    var weeklyDone: [Int] = []
    var weeklyUndone: [Int] = []
    var addWeekly = 0
    var locked = 0

    func actions() -> HomeActions {
        HomeActions(
            onComplete: { self.completed.append($0) },
            onUndo: { self.undone.append($0) },
            onPhoto: { id, _ in self.photos.append(id) },
            onOpenPermissions: { self.permissions += 1 },
            onOpenHabits: { self.habits += 1 },
            onFirstLandingSeen: { self.firstLanding += 1 },
            onWeeklyDone: { self.weeklyDone.append($0) },
            onWeeklyUndo: { self.weeklyUndone.append($0) },
            onAddWeeklyGoal: { self.addWeekly += 1 },
            onOpenLocked: { self.locked += 1 }
        )
    }

    var nothing: Bool {
        completed.isEmpty && undone.isEmpty && photos.isEmpty && permissions == 0 && habits == 0 && firstLanding == 0
            && weeklyDone.isEmpty && weeklyUndone.isEmpty && addWeekly == 0 && locked == 0
    }
}
