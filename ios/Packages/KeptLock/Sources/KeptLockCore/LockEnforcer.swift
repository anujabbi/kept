import Foundation
import KeptCore
import KeptData
import os

/// The part of Screen Time the enforcer drives. `ScreenTime` (KeptLock) is the real one; a test
/// passes a fake, which is how the enforcer is checked on a Mac, where Screen Time does not exist.
///
/// The calls are synchronous because Apple's are. None of them may need the main actor: the
/// monitor extension runs them while its callback's thread is blocked waiting.
public protocol ScreenTimeSystem: Sendable {
    /// Whether KEPT may use Screen Time.
    func access() async -> ScreenTimeAccess

    /// Shields every app and site except the stored exceptions (`Settings.exceptionsSelection`,
    /// nil for none). Leaves the shield alone when it is already exactly that.
    func shieldEverything(except exceptions: Data?)

    /// Takes the shield away, if it is up.
    func clearShield()

    /// The schedules Screen Time is monitoring under KEPT's names (`LockActivityNames.prefix`).
    func monitoredSchedules() -> [LockSchedule]

    /// Registers `schedule`. Throws what Screen Time throws: no access, too many activities, a
    /// schedule it will not take.
    func startMonitoring(_ schedule: LockSchedule) throws

    func stopMonitoring(_ names: [String])
}

/// Keeps Apple's shield and the Screen Time schedules in line with the stored state: the
/// `LockEnforcing` seam of the data layer.
///
/// `refresh()` reads the lock state, asks `LockPlanner` what should be true, and makes it so:
/// what the shield says is written for the shield extension, the shield goes up or comes down,
/// the schedules are registered or stopped where they differ from the plan, and a protection gap
/// is recorded when Screen Time access is off while the daily lock is due.
///
/// It is safe to call often and from both the app and the monitor extension: a pass that finds
/// everything as planned changes nothing, passes in one process run one after another, and two
/// processes that refresh at once both write the same answer. If the state cannot be read, the
/// shield and the schedules are left exactly as they are.
///
/// Only the app registers schedules (`registersSchedules`). Everything that changes which
/// schedules are wanted happens in the app: a setting, a break, onboarding. Registering a schedule
/// that is under way wakes the monitor at once, so a monitor that registered could, if Screen Time
/// ever reported its schedules back differently from how they were set, wake itself for ever.
/// The monitor therefore only stops schedules that are over (a finished break's).
public actor LockEnforcer: LockEnforcing {
    private let lock: LockRepository
    private let time: TimeSource
    private let system: any ScreenTimeSystem
    private let surface: ShieldSurface?
    private let registersSchedules: Bool
    private let onGapRecorded: @Sendable (_ reason: String) async -> Void
    private var tail: Task<LockPlan?, Never>?

    /// `surface` is where the shield's words go; nil writes none. `registersSchedules` is true in
    /// the app and false in the monitor extension. `onGapRecorded` is called after a protection
    /// gap is stored, with its reason: the place to post Android's "The lock stopped"
    /// notification from.
    public init(
        lock: LockRepository,
        time: TimeSource,
        system: any ScreenTimeSystem,
        surface: ShieldSurface? = .shared,
        registersSchedules: Bool = true,
        onGapRecorded: @escaping @Sendable (_ reason: String) async -> Void = { _ in }
    ) {
        self.lock = lock
        self.time = time
        self.system = system
        self.surface = surface
        self.registersSchedules = registersSchedules
        self.onGapRecorded = onGapRecorded
    }

    public init(
        graph: KeptGraph,
        system: any ScreenTimeSystem,
        surface: ShieldSurface? = .shared,
        registersSchedules: Bool = true,
        onGapRecorded: @escaping @Sendable (_ reason: String) async -> Void = { _ in }
    ) {
        self.init(
            lock: graph.lock, time: graph.time, system: system, surface: surface,
            registersSchedules: registersSchedules, onGapRecorded: onGapRecorded
        )
    }

    public func refresh() async {
        _ = await apply()
    }

    /// `refresh()`, returning the plan it applied, or nil when the state could not be read.
    ///
    /// Each call waits for the calls before it and then makes its own pass, so when it returns
    /// the shield reflects everything stored before the call. A pass runs to its end even if the
    /// caller's task is cancelled.
    @discardableResult
    public func apply() async -> LockPlan? {
        let previous = tail
        let pass = Task {
            _ = await previous?.value
            return await self.pass()
        }
        tail = pass
        return await pass.value
    }

    private func pass() async -> LockPlan? {
        // Asked first: the answer can take a moment the first time, and the state should be
        // read as late as it can be.
        let access = await system.access()
        let state: LockState
        do {
            state = try await lock.currentState()
        } catch {
            Log.lock.error("refresh: the lock state could not be read, nothing changed: \(String(describing: error), privacy: .public)")
            return nil
        }
        let plan = LockPlanner.plan(state: state, now: time.now(), zone: time.zone(), access: access)

        // The words before the shield, so a shield that goes up never shows the last lock's words.
        do {
            try surface?.writeFace(plan.face)
        } catch {
            Log.lock.error("refresh: the shield's words could not be written: \(String(describing: error), privacy: .public)")
        }

        if plan.shielded {
            system.shieldEverything(except: state.settings.exceptionsSelection)
        } else {
            system.clearShield()
        }

        var changes = ScheduleSync.changes(wanted: plan.schedules, monitored: system.monitoredSchedules())
        if !registersSchedules {
            // Stop what is over; leave to the app anything that would have to be registered.
            let wanted = Set(plan.schedules.map(\.name))
            changes = ScheduleSync.Changes(stop: changes.stop.filter { !wanted.contains($0) }, start: [])
        }
        if !changes.stop.isEmpty { system.stopMonitoring(changes.stop) }
        for schedule in changes.start {
            do {
                try system.startMonitoring(schedule)
            } catch {
                // Without Screen Time access every one of these fails; the refresh after access
                // is granted registers them.
                Log.lock.error("refresh: \(schedule.name, privacy: .public) was not registered: \(String(describing: error), privacy: .public)")
            }
        }

        if let gap = plan.gap {
            do {
                try await lock.recordProtectionGap(startMillis: gap.startMillis, endMillis: gap.endMillis, reason: gap.reason)
                await onGapRecorded(gap.reason)
            } catch {
                Log.lock.error("refresh: the protection gap could not be recorded: \(String(describing: error), privacy: .public)")
            }
        }

        let reason = plan.reason.map { String(describing: $0) } ?? "none"
        Log.lock.info("refresh: lock=\(reason, privacy: .public) access=\(String(describing: access), privacy: .public) schedules=\(plan.schedules.count) changed=\(changes.start.count + changes.stop.count) gap=\(plan.gap != nil)")
        return plan
    }
}

/// One log for the lock, in the app and in the extensions: Console.app, subsystem
/// `com.zenai.kept.ios`, category `lock`. Nothing personal is written to it.
enum Log {
    static let lock = Logger(subsystem: "com.zenai.kept.ios", category: "lock")
}
