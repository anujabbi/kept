// Port of feature/lock/BreakTimer.kt.

import Foundation
import KeptCore
import Observation

/// Where the break screen keeps what must outlive the screen and the process: when it opened and
/// whether Sprig's rise has played. It stands in for Android's `SavedStateHandle`, but it is kept
/// on disk, so it also survives the app being closed by hand and the phone restarting.
@MainActor
public protocol BreakTimerStore: AnyObject {
    func integer(_ key: String) -> Int?
    /// Stores `value` under `key`, or removes the key for nil.
    func setInteger(_ value: Int?, _ key: String)
}

/// The app's own `UserDefaults`. Only the app shows the break screen, so nothing here has to be
/// shared with the extensions.
@MainActor
public final class DefaultsBreakTimerStore: BreakTimerStore {
    private let defaults: UserDefaults

    public init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func integer(_ key: String) -> Int? { defaults.object(forKey: Self.prefix + key) as? Int }

    public func setInteger(_ value: Int?, _ key: String) {
        if let value { defaults.set(value, forKey: Self.prefix + key) } else { defaults.removeObject(forKey: Self.prefix + key) }
    }

    /// Forgets a break in progress. "Start fresh" after a restore (#319): a break saved on the
    /// iPhone the backup was made on means nothing here.
    public func clear() {
        for key in BreakTimer.savedKeys { setInteger(nil, key) }
    }

    private static let prefix = "lock."
}

/// Kept in memory only: previews and tests.
@MainActor
public final class MemoryBreakTimerStore: BreakTimerStore {
    private var values: [String: Int] = [:]

    public init() {}

    public func integer(_ key: String) -> Int? { values[key] }
    public func setInteger(_ value: Int?, _ key: String) { values[key] = value }
}

/// The break screen's state: whether it is showing, its countdown, and whether Sprig's rise has
/// played. It lives in `LockViewModel`, with when the screen opened kept in `saved`, so the app
/// going to the background, being closed or the phone restarting neither drops the break screen
/// nor restarts its minute (issue #128). The countdown reads `elapsedMs`, a clock that only moves
/// forward and that the person cannot set (`BreakTimer.elapsedRealtime`), so changing the
/// phone's time cannot shorten it.
///
/// That clock starts again from zero when the phone restarts. A saved start that lies ahead of it
/// can only come from before a restart; the time waited is then read once from `wallMs`, the
/// phone's own date and time, and the start is moved onto the new clock. A restart that goes
/// unnoticed (the break began within the phone's first moments, and it has been on for longer
/// since) reads as less time waited than really passed, never more.
@MainActor @Observable
public final class BreakTimer {
    @ObservationIgnored private let saved: any BreakTimerStore
    @ObservationIgnored private let elapsedMs: @MainActor () -> Int
    @ObservationIgnored private let wallMs: @MainActor () -> Int
    @ObservationIgnored private let sleep: @MainActor (Int) async throws -> Void
    @ObservationIgnored private let total: Int

    private var startedAt: Int?

    /// True while the break screen is up.
    public var breaking: Bool { startedAt != nil }

    /// Seconds until "Unlock" is allowed; `total` when no break is running.
    public private(set) var secondsLeft: Int

    /// False until Sprig's rise has started once for this break; a screen built again does not replay it.
    public private(set) var introPlayed: Bool

    @ObservationIgnored private var job: Task<Void, Never>?

    /// `sleep` waits that many milliseconds; a test passes its own so time moves when it says.
    /// Android's `scope` has no counterpart: the countdown is a task of its own.
    public init(
        saved: any BreakTimerStore,
        elapsedMs: @escaping @MainActor () -> Int = { BreakTimer.elapsedRealtime() },
        wallMs: @escaping @MainActor () -> Int = { Int((Date().timeIntervalSince1970 * 1000).rounded(.down)) },
        sleep: @escaping @MainActor (Int) async throws -> Void = { try await Task.sleep(for: .milliseconds($0)) },
        total: Int = breakCountdownSeconds
    ) {
        self.saved = saved
        self.elapsedMs = elapsedMs
        self.wallMs = wallMs
        self.sleep = sleep
        self.total = total
        let now = elapsedMs()
        let start = Self.restoredStart(saved, nowMs: now, wallNowMs: wallMs())
        startedAt = start
        secondsLeft = start.map { BreakCountdown.secondsLeft(startedAtMs: $0, nowMs: now, total: total) } ?? total
        introPlayed = saved.integer(Key.introPlayed) == 1
        if breaking { tick() }
    }

    /// Milliseconds since the phone started, counting the time it spends asleep: Android's
    /// `SystemClock.elapsedRealtime()`. Setting the phone's date or time does not move it.
    public nonisolated static func elapsedRealtime() -> Int {
        Int(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) / 1_000_000)
    }

    /// "Break the lock": the screen opens and the minute starts now. Returns false if it was already open.
    @discardableResult
    public func start() -> Bool {
        if breaking { return false }
        let now = elapsedMs()
        startedAt = now
        saved.setInteger(now, Key.startedAt)
        saved.setInteger(wallMs(), Key.startedWall)
        setIntro(false)
        tick()
        return true
    }

    /// "Never mind, go back", or the screen closing: the next break starts from a full minute.
    public func cancel() {
        job?.cancel()
        job = nil
        startedAt = nil
        saved.setInteger(nil, Key.startedAt)
        saved.setInteger(nil, Key.startedWall)
        secondsLeft = total
        setIntro(false)
    }

    /// The screen is closing with the break page still on it: nothing of this break is kept for
    /// the next showing, while the page itself stays as it is until the screen is gone. Android
    /// gets the same from finishing the activity, which throws its saved state away.
    public func forget() {
        saved.setInteger(nil, Key.startedAt)
        saved.setInteger(nil, Key.startedWall)
        saved.setInteger(nil, Key.introPlayed)
    }

    public func markIntroPlayed() { setIntro(true) }

    /// Whole seconds the screen has been open.
    public func secondsWaited() -> Int {
        startedAt.map { BreakCountdown.secondsWaited(startedAtMs: $0, nowMs: elapsedMs()) } ?? 0
    }

    private func setIntro(_ played: Bool) {
        introPlayed = played
        saved.setInteger(played ? 1 : 0, Key.introPlayed)
    }

    private func tick() {
        job?.cancel()
        job = Task { [weak self, sleep] in
            while !Task.isCancelled {
                guard let wait = self?.step() else { return }
                do { try await sleep(wait) } catch { return }
            }
        }
    }

    /// Reads the clock into `secondsLeft`. Returns how long until the next second, or nil when
    /// the countdown is over or the break was closed.
    private func step() -> Int? {
        guard let start = startedAt else { return nil }
        let now = elapsedMs()
        let left = BreakCountdown.secondsLeft(startedAtMs: start, nowMs: now, total: total)
        if secondsLeft != left { secondsLeft = left }
        if left == 0 { return nil }
        return BreakCountdown.untilNextTickMs(startedAtMs: start, nowMs: now)
    }

    /// The saved start on the clock as it runs now, or nil when no break is open.
    private static func restoredStart(_ saved: any BreakTimerStore, nowMs: Int, wallNowMs: Int) -> Int? {
        guard let start = saved.integer(Key.startedAt) else { return nil }
        if nowMs >= start { return start }
        // The phone restarted since the break began. Count what its date and time say has passed
        // (never less than nothing), and keep the start on the new clock from here on.
        let waited = max(wallNowMs - (saved.integer(Key.startedWall) ?? wallNowMs), 0)
        let moved = nowMs - waited
        saved.setInteger(moved, Key.startedAt)
        return moved
    }

    private enum Key {
        static let startedAt = "break_started_at"
        /// The phone's date and time when the break began, in milliseconds since 1970.
        static let startedWall = "break_started_wall"
        static let introPlayed = "break_intro_played"
    }

    /// Every key the timer keeps in its store.
    static let savedKeys = [Key.startedAt, Key.startedWall, Key.introPlayed]
}
