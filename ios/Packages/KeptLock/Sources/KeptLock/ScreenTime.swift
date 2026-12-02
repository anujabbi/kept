#if os(iOS)
import DeviceActivity
import FamilyControls
import Foundation
import KeptData
import KeptLockCore
import ManagedSettings

/// Screen Time itself: the shield on the one `ManagedSettingsStore` (`LockNames.store`), the
/// schedules in `DeviceActivityCenter`, and whether KEPT has access. `LockEnforcer` decides; this
/// only does.
///
/// Nothing here is kept between calls. Apple's store and center are cheap to make, are not
/// `Sendable`, and hold their state in the system, so each call makes its own.
///
/// None of this works in the Simulator, where Screen Time is absent: the calls return and nothing
/// is shielded.
public struct ScreenTime: ScreenTimeSystem {
    private let role: KeptDatabase.Role

    /// `role` is the process asking, as for the store: the app, or one of its extensions.
    public init(role: KeptDatabase.Role) {
        self.role = role
    }

    /// In the app, "not asked yet" is waited on for a moment the first time (Screen Time loads its
    /// answer after the process starts) and then believed. In an extension there is nothing to
    /// wait for and that answer is not believed: see `ScreenTimeAuthorization`.
    ///
    /// The Simulator has no Screen Time to grant, so there the answer is never held against the
    /// day: no protection gap is recorded on a Simulator.
    public func access() async -> ScreenTimeAccess {
        #if targetEnvironment(simulator)
        return .unknown
        #else
        switch role {
        case .app: return await ScreenTimeAuthorization.settledAccess()
        case .appExtension: return ScreenTimeAuthorization.access(notDetermined: .unknown)
        }
        #endif
    }

    public func shieldEverything(except exceptions: Data?) {
        let selection = ExceptionsSelection.decode(exceptions)
        let apps = ShieldSettings.ActivityCategoryPolicy<Application>.all(except: selection.applicationTokens)
        let sites = ShieldSettings.ActivityCategoryPolicy<WebDomain>.all(except: selection.webDomainTokens)
        let store = ManagedSettingsStore(named: LockNames.store)
        // Written every time, even when the store already reads the same. What the store reads
        // back is what this process last wrote, not what Screen Time applied: a shield written
        // before access was granted reads as set but never takes effect, and skipping "unchanged"
        // writes left the phone unlocked for good.
        store.shield.applicationCategories = apps
        store.shield.webDomainCategories = sites
    }

    public func clearShield() {
        let store = ManagedSettingsStore(named: LockNames.store)
        let shield = store.shield
        // KEPT only ever sets the two category policies; the other two are looked at so that
        // anything an earlier build left in the store is cleared with them.
        if shield.applicationCategories != nil || shield.webDomainCategories != nil || shield.applications != nil || shield.webDomains != nil {
            store.clearAllSettings()
        }
    }

    public func monitoredSchedules() -> [LockSchedule] {
        let center = DeviceActivityCenter()
        return center.activities.filter { $0.rawValue.hasPrefix(LockActivityNames.prefix) }.map { activity in
            guard let schedule = center.schedule(for: activity) else {
                // Listed, but with no schedule to read: reported as one that matches nothing
                // wanted, so it is registered again if wanted and stopped if not.
                return LockSchedule(name: activity.rawValue, start: .ofSecondOfDay(0), end: .ofSecondOfDay(0), repeats: false)
            }
            return LockSchedule(
                name: activity.rawValue, start: Self.time(schedule.intervalStart), end: Self.time(schedule.intervalEnd), repeats: schedule.repeats
            )
        }
    }

    public func startMonitoring(_ schedule: LockSchedule) throws {
        try DeviceActivityCenter().startMonitoring(
            DeviceActivityName(schedule.name),
            during: DeviceActivitySchedule(
                intervalStart: Self.components(schedule.start), intervalEnd: Self.components(schedule.end), repeats: schedule.repeats
            )
        )
    }

    public func stopMonitoring(_ names: [String]) {
        // An empty list would stop every activity: that is what Apple's call means by it.
        guard !names.isEmpty else { return }
        DeviceActivityCenter().stopMonitoring(names.map { DeviceActivityName($0) })
    }

    /// A time of day and nothing else: the schedule is for that time on whichever day it is.
    private static func components(_ time: LockSchedule.Time) -> DateComponents {
        DateComponents(hour: time.hour, minute: time.minute, second: time.second)
    }

    private static func time(_ components: DateComponents) -> LockSchedule.Time {
        LockSchedule.Time(hour: components.hour ?? 0, minute: components.minute ?? 0, second: components.second ?? 0)
    }
}

extension LockEnforcer {
    /// The app's enforcer: the real Screen Time and the shared App Group folder. Build one when
    /// the app starts and keep it. `onGapRecorded` is called with the reason after a protection
    /// gap is stored.
    ///
    /// An extension does not build one: the monitor's is inside `MonitorSession.screenTime`.
    public static func screenTime(
        graph: KeptGraph,
        onGapRecorded: @escaping @Sendable (_ reason: String) async -> Void = { _ in }
    ) -> LockEnforcer {
        LockEnforcer(graph: graph, system: ScreenTime(role: .app), surface: .shared, registersSchedules: true, onGapRecorded: onGapRecorded)
    }
}

extension MonitorSession {
    /// The monitor extension's session over the real Screen Time and the shared store.
    /// `recapNotifier` and `postMustDoNotices` are where the notifications package plugs in.
    public static func screenTime(
        recapNotifier: any RecapNotifier = NoRecap(),
        postMustDoNotices: @escaping MustDoNotices = { _ in },
        onGapRecorded: @escaping @Sendable (_ reason: String) async -> Void = { _ in }
    ) -> MonitorSession {
        MonitorSession(
            system: ScreenTime(role: .appExtension),
            recapNotifier: recapNotifier,
            postMustDoNotices: postMustDoNotices,
            onGapRecorded: onGapRecorded
        )
    }
}
#endif
