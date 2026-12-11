import Foundation
import KeptCore
import KeptData

/// What the monitor extension does each time Screen Time wakes it, at the start or the end of one
/// of KEPT's schedules, with the app closed.
///
/// Every wake-up does the same three things in order, whichever schedule it was for:
///
/// 1. closes any day that has ended (`RolloverRunner.runPending`). The `rollover` schedule's
///    start at midnight is the wake-up meant for it; running it on the others too costs one empty
///    transaction and catches a midnight that was missed (the phone was off, or not unlocked since
///    it restarted);
/// 2. brings the shield in line with the stored state and stops a finished break's schedule
///    (`LockEnforcer`; registering schedules is the app's job alone);
/// 3. posts and takes down the weekly goals' must-do notices (`postMustDoNotices`), which Android
///    does from the lock service's tick.
///
/// The extension has about 6 MB of memory. A wake-up opens the store, does this and lets the
/// store go; nothing is kept between wake-ups and wake-ups run one at a time, so one store is
/// open at most.
public struct MonitorSession: Sendable {
    /// Posts and clears the must-do notices for the state in `graph` (`MustDoNotice.decide`).
    /// It runs while the extension's callback thread is blocked, so it must not need the main
    /// actor.
    public typealias MustDoNotices = @Sendable (_ graph: KeptGraph) async -> Void

    private let system: any ScreenTimeSystem
    private let surface: ShieldSurface?
    private let time: TimeSource
    private let recapNotifier: any RecapNotifier
    private let postMustDoNotices: MustDoNotices
    private let onGapRecorded: @Sendable (_ reason: String) async -> Void
    private let openDatabase: @Sendable () throws -> KeptDatabase
    private let markDirectory: URL?
    private let pause: @Sendable (_ millis: Int) async -> Void

    /// A wake-up that comes this close before the moment it was set for waits for the moment.
    static let earlyMillis = 2_000

    /// `recapNotifier` and `postMustDoNotices` are where the notifications package plugs in; the
    /// defaults show nothing. `openDatabase` is the shared store in the extension's role unless a
    /// test says otherwise, and `markDirectory` is where this install's mark is kept
    /// (`RestoreGate`): the App Group container, beside the store.
    public init(
        system: any ScreenTimeSystem,
        recapNotifier: any RecapNotifier = NoRecap(),
        postMustDoNotices: @escaping MustDoNotices = { _ in },
        onGapRecorded: @escaping @Sendable (_ reason: String) async -> Void = { _ in },
        surface: ShieldSurface? = .shared,
        time: TimeSource = .system,
        openDatabase: @escaping @Sendable () throws -> KeptDatabase = { try .openShared(role: .appExtension) },
        markDirectory: URL? = AppGroup.containerURL
    ) {
        self.init(
            system: system, recapNotifier: recapNotifier, postMustDoNotices: postMustDoNotices, onGapRecorded: onGapRecorded,
            surface: surface, time: time, openDatabase: openDatabase, markDirectory: markDirectory,
            pause: { millis in try? await Task.sleep(for: .milliseconds(millis)) }
        )
    }

    /// `pause` waits that many milliseconds; a test moves its clock instead.
    init(
        system: any ScreenTimeSystem,
        recapNotifier: any RecapNotifier,
        postMustDoNotices: @escaping MustDoNotices,
        onGapRecorded: @escaping @Sendable (_ reason: String) async -> Void,
        surface: ShieldSurface?,
        time: TimeSource,
        openDatabase: @escaping @Sendable () throws -> KeptDatabase,
        markDirectory: URL?,
        pause: @escaping @Sendable (_ millis: Int) async -> Void
    ) {
        self.system = system
        self.recapNotifier = recapNotifier
        self.postMustDoNotices = postMustDoNotices
        self.onGapRecorded = onGapRecorded
        self.surface = surface
        self.time = time
        self.openDatabase = openDatabase
        self.markDirectory = markDirectory
        self.pause = pause
    }

    /// One wake-up: open the store, do the work, let it go. `activity` and `started` only go to
    /// the log.
    public func wake(activity: String, started: Bool) async {
        Log.lock.info("monitor: \(activity, privacy: .public) \(started ? "started" : "ended", privacy: .public)")
        let graph: KeptGraph
        do {
            graph = KeptGraph(database: try openDatabase(), time: time, recap: recapNotifier)
        } catch {
            // Before the first unlock after a restart the file cannot be read. The shield stays
            // as the system kept it, and the next wake-up tries again.
            Log.lock.error("monitor: the store could not be opened: \(String(describing: error), privacy: .public)")
            return
        }
        // Data a backup brought back, and the person has not yet said whether to keep it (#319):
        // no day is closed, nothing is locked and nothing is posted on the strength of it. It is
        // Android's boot receiver holding back; the app does the same on its side.
        if await RestoreGate(directory: markDirectory, prefs: graph.prefs).isPending() {
            Log.lock.info("monitor: the restore question is open, so nothing is done")
            return
        }
        let enforcer = LockEnforcer(graph: graph, system: system, surface: surface, registersSchedules: false, onGapRecorded: onGapRecorded)
        let plan = await closeDaysAndRefresh(graph, enforcer)
        // The rules read the clock, so a wake-up that arrives a moment before its time finds
        // nothing to change, and nothing would wake the monitor again. If a change is that
        // close, wait for it and look again.
        if let next = plan?.nextChange {
            let early = time.now().millisUntil(next)
            if early > 0, early <= Self.earlyMillis {
                await pause(early + 50)
                _ = await closeDaysAndRefresh(graph, enforcer)
            }
        }
        await postMustDoNotices(graph)
    }

    private func closeDaysAndRefresh(_ graph: KeptGraph, _ enforcer: LockEnforcer) async -> LockPlan? {
        do {
            _ = try await graph.rollover.runPending()
        } catch {
            Log.lock.error("monitor: rollover failed: \(String(describing: error), privacy: .public)")
        }
        return await enforcer.apply()
    }

    /// `wake`, for the extension's callbacks, which are synchronous: when one returns, the system
    /// may stop the process, so the work has to be finished by then.
    ///
    /// The calling thread waits here for the work, which runs on Swift's concurrency pool. That
    /// is safe because the thread is the system's, not one of the pool's (so the pool is not
    /// starved), and nothing in `wake` needs the main actor (so waiting on the main thread, if
    /// that is where the callback arrives, cannot deadlock). The wait is bounded: after `timeout`
    /// seconds the callback returns anyway. Returns false when it gave up.
    @discardableResult
    public func wakeAndWait(activity: String, started: Bool, timeout: Double = 20) -> Bool {
        Self.oneAtATime.lock()
        defer { Self.oneAtATime.unlock() }
        return Blocking.run(timeout: timeout) { await wake(activity: activity, started: started) }
    }

    /// Two schedules often share an edge (night ends as the daily window opens; midnight), and
    /// their callbacks can arrive together. One store at a time fits the memory limit; two might not.
    private static let oneAtATime = NSLock()
}

/// Runs asynchronous work from a callback that cannot be `async`.
public enum Blocking {
    /// Starts `work` and blocks the calling thread until it finishes or `timeout` seconds pass.
    /// True when it finished. Never call it from asynchronous code: it would block a thread of
    /// the pool the work needs.
    @discardableResult
    public static func run(timeout: Double, _ work: @escaping @Sendable () async -> Void) -> Bool {
        let done = DispatchSemaphore(value: 0)
        // A high priority: a thread of unknown priority is about to wait on it.
        Task.detached(priority: .userInitiated) {
            await work()
            done.signal()
        }
        return done.wait(timeout: .now() + timeout) == .success
    }
}
