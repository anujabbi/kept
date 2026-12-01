import KeptAccount
import KeptAnalytics
import KeptCore
import KeptData
import SwiftUI

/// Everything a view model can reach, handed to each screen by the app shell. It stands in for the
/// constructor injection the Android view models get from Hilt.
public struct Dependencies: Sendable {
    /// The store and everything built on it (see `KeptGraph`).
    public var graph: KeptGraph
    public var analytics: any Analytics
    public var accounts: any AccountRepository
    public var permissions: any PermissionsSource
    public var lockControl: any LockEnforcing
    public var reminders: any ReminderScheduling
    public var exceptionsUI: ExceptionsUI

    public init(
        graph: KeptGraph,
        analytics: any Analytics = NoOpAnalytics(),
        accounts: any AccountRepository = NoAccount(),
        permissions: any PermissionsSource = FixedPermissions(),
        lockControl: any LockEnforcing = NoLockEnforcement(),
        reminders: any ReminderScheduling = NoReminders(),
        exceptionsUI: ExceptionsUI = .unavailable
    ) {
        self.graph = graph
        self.analytics = analytics
        self.accounts = accounts
        self.permissions = permissions
        self.lockControl = lockControl
        self.reminders = reminders
        self.exceptionsUI = exceptionsUI
    }

    public var time: TimeSource { graph.time }
    public var prefs: KeptPreferences { graph.prefs }
    public var habits: HabitRepository { graph.habits }
    public var days: DayRepository { graph.days }
    public var weeklyGoals: WeeklyGoalRepository { graph.weeklyGoals }
    public var sprig: SprigRepository { graph.sprig }
    public var lock: LockRepository { graph.lock }
    public var promises: PromiseRepository { graph.promises }
    public var actions: HabitActions { graph.actions }
    public var rollover: RolloverRunner { graph.rollover }
    public var seeder: DebugSeeder { graph.seeder }

    /// Where Android starts the lock service and schedules its workers (`ForegroundWatcherService.start`,
    /// `WorkScheduler.scheduleAll`, `scheduleReminders`): bring the shields and the reminders in
    /// line with what was just stored. The app shell also does this whenever the lock state
    /// changes while the app is in front, so calling it twice is harmless.
    public func stateChanged() async {
        await lockControl.refresh()
        await reminders.rescheduleAll()
    }

    /// An empty in-memory store with do-nothing services, for previews and tests.
    public static func inMemory(time: TimeSource = .system) throws -> Dependencies {
        Dependencies(graph: KeptGraph(database: try .inMemory(), time: time))
    }
}

/// The parts of the exceptions page that need Apple's FamilyControls, which only exists on iOS and
/// so cannot be imported here. The app passes in the real ones.
public struct ExceptionsUI: Sendable {
    /// A view that shows Apple's app picker while the binding is true, and saves what was picked.
    /// It takes no space; the exceptions page places it in its body.
    public var picker: @MainActor @Sendable (Binding<Bool>) -> AnyView
    /// The apps and sites the person picked, one row each, in the page's row style.
    public var rows: @MainActor @Sendable () -> AnyView

    public init(
        picker: @escaping @MainActor @Sendable (Binding<Bool>) -> AnyView,
        rows: @escaping @MainActor @Sendable () -> AnyView
    ) {
        self.picker = picker
        self.rows = rows
    }

    /// Nothing to pick and nothing picked: previews, tests, and a Mac.
    public static let unavailable = ExceptionsUI(picker: { _ in AnyView(EmptyView()) }, rows: { AnyView(EmptyView()) })
}
