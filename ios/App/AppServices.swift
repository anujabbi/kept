import KeptAccount
import KeptAccountSupabase
import KeptAnalytics
import KeptAnalyticsPostHog
import KeptCore
import KeptData
import KeptFeatures
import KeptLock
import KeptLockCore
import KeptLockUI
import KeptNotify
import OSLog
import SwiftUI
import UIKit

/// Everything that lives as long as the app: the store, the lock, the notifications, analytics and
/// the account, built once and joined together. It stands in for Android's Hilt modules and
/// `KeptApplication`.
@MainActor
final class AppServices {
    static let shared = AppServices()

    let deps: Dependencies
    let navigator = AppNavigator()

    private let graph: KeptGraph
    private let analytics: any Analytics
    private let notifications = KeptNotifications()
    private let foreground = AppForeground()
    private let enforcer: LockEnforcer
    private let reminders: ReminderScheduler
    private let notificationDelegate: NotificationDelegate
    private let log = Logger(subsystem: "com.zenai.kept.ios", category: "app")
    private var watchers: [Task<Void, Never>] = []

    private init() {
        let config = AppConfig.current
        let time = TimeSource.system

        // The store. If the shared container cannot be opened the app still runs, on a store
        // that lasts until it quits, rather than crash at launch.
        let database: KeptDatabase
        do {
            database = try KeptDatabase.openShared(role: .app)
        } catch {
            log.fault("the shared store could not be opened: \(String(describing: error), privacy: .public)")
            // An in-memory SQLite database has nothing to fail on.
            database = (try? KeptDatabase.inMemory()) ?? { fatalError("no store can be opened") }()
        }

        let analytics = PostHogAnalytics.start(
            projectToken: config.postHogProjectToken, host: config.postHogHost,
            enabled: true,  // corrected from the stored switch as soon as the store is read, below
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
            osVersion: UIDevice.current.systemVersion, deviceModel: Self.deviceModel()
        )
        self.analytics = analytics

        let notifications = self.notifications
        let foreground = self.foreground
        let graph = KeptGraph(
            database: database, time: time,
            analytics: DataAnalyticsAdapter(analytics: analytics),
            dayCompletion: NotificationDayCompletion(notifications: notifications, foreground: foreground, database: database, time: time),
            recap: notifications
        )
        self.graph = graph

        let enforcer = LockEnforcer.screenTime(graph: graph) { reason in
            analytics.capture(event: AnalyticsEvents.protectionGapRecorded, properties: [AnalyticsProperties.reason: AnalyticsValues.Reason.permissionMissing])
            await notifications.protectionLost(reason)
        }
        self.enforcer = enforcer

        let reminders = ReminderScheduler(
            habits: graph.habits, prefs: graph.prefs, notifications: notifications, time: time, analytics: analytics,
            mustDo: MustDoNotifier(prefs: graph.prefs, notifications: notifications), lock: graph.lock
        )
        self.reminders = reminders

        let accounts = AccountModule.accountRepository(
            supabaseURL: config.supabaseURL?.absoluteString,
            supabasePublishableKey: config.supabasePublishableKey,
            googleIOSClientID: config.googleIOSClientID
        )
        let permissions = SystemPermissions(notifications: notifications, analytics: analytics) { _ in
            // Schedules cannot be registered before Screen Time access exists, and nothing is
            // scheduled while notifications are not allowed.
            await enforcer.refresh()
            await reminders.rescheduleAll()
        }
        let lock = graph.lock
        deps = Dependencies(
            graph: graph, analytics: analytics, accounts: accounts, permissions: permissions,
            lockControl: enforcer, reminders: reminders,
            exceptionsUI: ExceptionsUI(
                picker: { shown in
                    AnyView(ExceptionsPicker(isPresented: shown, lock: lock) {
                        await enforcer.refresh()
                    })
                },
                rows: { AnyView(ExceptionsRows(lock: lock)) }
            ),
            reviews: StoreReviewRequester(), appStoreId: config.appStoreID,
            // The mark sits beside the store, where the extensions can see it too.
            restoreGate: RestoreGate(directory: AppGroup.containerURL, prefs: graph.prefs),
            wiper: LocalDataWiper(
                database: database, prefs: graph.prefs,
                proofDirectory: AppGroup.containerURL?.appendingPathComponent(ProofFiles.folder, isDirectory: true)
            ) {
                await accounts.clearOnPhone()
                // What only an iPhone keeps outside the store, and a backup brings back with it:
                // the reminders already handed to the system, and a break in progress.
                DefaultsReminderLedger().save([])
                await MainActor.run { DefaultsBreakTimerStore().clear() }
            }
        )

        let navigator = self.navigator
        let receiver = NotificationActionReceiver(
            actions: graph.actions,
            poster: ReminderPoster(habits: graph.habits, prefs: graph.prefs, notifications: notifications, time: time),
            analytics: analytics, habits: graph.habits, lock: enforcer, reminders: reminders
        )
        notificationDelegate = NotificationDelegate(receiver: receiver) { route in
            navigator.open(pendingRoute: route.value)
        }
        notificationDelegate.install()

        startWatching()
        applyLaunchArguments()
    }

    // MARK: Lifecycle

    /// Every return to the front. The work itself is `AppViewModel.onResume`, which the root view
    /// runs; this is the part only the app target can do.
    func cameToFront() {
        foreground.set(true)
        graph.database.resume()
        let notifications = self.notifications
        Task {
            await notifications.clearOpenKept()
            await flushLockShown()
        }
    }

    func wentToBack() {
        foreground.set(false)
        // Writes from here on would hold a lock on the shared file while the app is suspended,
        // which iOS answers by killing the app.
        graph.database.suspend()
    }

    /// A link opened the app: Google's sign-in coming back, or a `kept://` route.
    func open(_ url: URL) {
        if AccountModule.handle(url) { return }
        if let route = NotificationRoute.parse(url: url) { navigator.open(pendingRoute: route.value) }
    }

    // MARK: Keeping things in step

    /// On Android a service polls every second. Here these loops do the same job while the app is
    /// alive: whenever the stored state changes, bring the lock, the reminders, the shield's Sprig
    /// and the analytics properties in line with it.
    private func startWatching() {
        let deps = self.deps
        let graph = self.graph
        let analytics = self.analytics
        watchers.append(Task {
            // The stored state only changes when something is written. The lock also changes with
            // the clock (the window opens, the give-up time passes, a break ends), so look again
            // every minute as well.
            for await _ in combineLatest(graph.lock.observeState(), graph.time.ticker(60_000)) { await deps.stateChanged() }
        })
        watchers.append(Task {
            for await sprig in graph.sprig.state() {
                ShieldIconWriter.update(sprig: sprig)
                analytics.register(key: AnalyticsProperties.streak, value: sprig.streakDays)
            }
        })
        watchers.append(Task {
            for await habits in graph.habits.observeHabits() {
                analytics.register(key: AnalyticsProperties.habitCount, value: habits.count)
            }
        })
        watchers.append(Task {
            for await settings in graph.prefs.settings() { analytics.restore(settings.analyticsEnabled) }
        })
        watchers.append(Task {
            // The clock was changed, or midnight passed with the app open.
            // Nothing while the restore question is open (#319): `dayMayHaveChanged` holds back.
            for await _ in NotificationCenter.default.notifications(named: UIApplication.significantTimeChangeNotification) {
                await deps.dayMayHaveChanged()
            }
        })
    }

    /// The shield's "Open KEPT" presses since the last look, counted by the shield-action
    /// extension, reported as Android reports each showing of its lock screen.
    private func flushLockShown() async {
        guard let presses = ShieldSurface.shared?.takeLockShown(), !presses.isEmpty,
              let settings = try? await graph.prefs.currentSettings() else { return }
        let zone = graph.time.zone()
        for press in presses {
            let due = GiveUpTime.instantFor(date: press.toLocalDate(zone: zone), lockFromMinute: settings.lockFromMinute, dueMinute: settings.dueMinute, zone: zone)
            analytics.capture(event: AnalyticsEvents.lockShown, properties: [AnalyticsProperties.minutesToDue: press.millisUntil(due) / Millis.perMinute])
        }
    }

    // MARK: Debug

    /// `-seed`, `-lockFrom N`, `-due N` (minutes of day), as Android's debug build reads its
    /// `seed`, `lock_from` and `due` intent extras. Debug builds only.
    private func applyLaunchArguments() {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        func value(_ name: String) -> Int? {
            guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
            return Int(arguments[index + 1])
        }
        launchSeed = arguments.contains("-seed")
        launchLockFrom = value("-lockFrom")
        launchDue = value("-due")
        #endif
    }

    private(set) var launchSeed = false
    private(set) var launchLockFrom: Int?
    private(set) var launchDue: Int?

    private static func deviceModel() -> String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}

/// The data layer reports through its own small protocol, so it does not depend on the analytics
/// package; this joins the two.
struct DataAnalyticsAdapter: DataAnalytics {
    let analytics: any Analytics

    func capture(event: String, properties: [String: DataAnalyticsValue]) {
        analytics.capture(event: event, properties: properties.mapValues { value -> any AnalyticsValue in
            switch value {
            case .bool(let bool): bool
            case .int(let int): int
            case .string(let string): string
            }
        })
    }
}
