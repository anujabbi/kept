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
    /// The App Store's review sheet (#270).
    public var reviews: any ReviewRequesting
    /// KEPT's numeric id on the App Store, for "Rate KEPT" (#270); nil in a build that has none.
    public var appStoreId: String?
    /// Whether a backup brought this store back and the person has not chosen yet (#319).
    public var restoreGate: RestoreGate
    /// "Start fresh" (#319).
    public var wiper: LocalDataWiper

    /// `restoreGate` and `wiper` default to ones with no shared container: nothing is ever
    /// pending, and a wipe clears the store and the sign-in.
    public init(
        graph: KeptGraph,
        analytics: any Analytics = NoOpAnalytics(),
        accounts: any AccountRepository = NoAccount(),
        permissions: any PermissionsSource = FixedPermissions(),
        lockControl: any LockEnforcing = NoLockEnforcement(),
        reminders: any ReminderScheduling = NoReminders(),
        exceptionsUI: ExceptionsUI = .unavailable,
        reviews: any ReviewRequesting = NoReviewRequests(),
        appStoreId: String? = nil,
        restoreGate: RestoreGate? = nil,
        wiper: LocalDataWiper? = nil
    ) {
        self.graph = graph
        self.analytics = analytics
        self.accounts = accounts
        self.permissions = permissions
        self.lockControl = lockControl
        self.reminders = reminders
        self.exceptionsUI = exceptionsUI
        self.reviews = reviews
        self.appStoreId = appStoreId
        self.restoreGate = restoreGate ?? RestoreGate(directory: nil, prefs: graph.prefs)
        self.wiper = wiper ?? LocalDataWiper(database: graph.database, prefs: graph.prefs, proofDirectory: nil) { await accounts.clearOnPhone() }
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
    public var reviewPrompter: ReviewPrompter { ReviewPrompter(prefs: prefs, requester: reviews) }

    /// Where Android starts the lock service and schedules its workers (`ForegroundWatcherService.start`,
    /// `WorkScheduler.scheduleAll`, `scheduleReminders`): bring the shields and the reminders in
    /// line with what was just stored. The app shell also does this whenever the lock state
    /// changes while the app is in front, so calling it twice is harmless.
    ///
    /// Nothing runs behind the restore question (#319): restored habits must not lock the phone
    /// or schedule reminders before the person has chosen. Android holds back its resume and its
    /// boot receiver; here every caller comes through this one place, so it is held back here.
    public func stateChanged() async {
        if await restoreGate.isPending() { return }
        await lockControl.refresh()
        await reminders.rescheduleAll()
    }

    /// Closes any days that ended, then `stateChanged()`: what a return to the front, midnight
    /// and a changed clock all need. Held back while the restore question is open, as above: a
    /// restored streak must not be rolled over before the person has said whether to keep it.
    public func dayMayHaveChanged() async {
        if await restoreGate.isPending() { return }
        _ = try? await rollover.runPending()
        await stateChanged()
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
