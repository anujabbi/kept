// Port of core/domain/GapRules.kt.

/// Decides whether a stale service heartbeat is a real protection gap (issue #2).
///
/// The heartbeat is written by the watcher service's poll loop. In deep Doze that loop is frozen,
/// so the heartbeat goes stale on a phone that is face-down on a desk and nothing at all has gone
/// wrong. Treating that as a gap marked the day unprotected for a user who did nothing.
///
/// A gap needs evidence that the phone was actually being used while unprotected: the phone was in
/// use during the stale window, or a lockable app was resumed during it. Two exclusions matter:
///
/// - A missing lock permission is not judged here at all. The service is still running and records
///   that gap itself from inside its tick, so a second, overlapping record from the watchdog would
///   double-count it and blame the wrong thing.
/// - Evidence from outside the window being judged is discarded. See `Input.evidenceFromMillis`:
///   the heartbeat can predate the lock window by hours, and last night's use is not today's gap.
/// - Use within `wakeTailMillis` of the end of the window does not count on its own. The watchdog
///   usually runs *because* the phone woke, so the wake that triggered the check would otherwise
///   turn a quiet night into an unprotected day.
///
/// - A stale heartbeat while only night lockdown holds the phone is never a gap (issue #164), with
///   or without use: see `Input.dailyLockActive`.
///
/// Pure Doze staleness is not a gap — it is still worth restarting the service, which is a separate
/// question (`Verdict.serviceLooksDead`).
public enum GapRules {
    /// How old the heartbeat may get before the service is presumed stopped.
    public static let staleAfterMillis = 2 * 60_000

    /// Use this recent is presumed to be the wake that let this check run, not evidence of a gap.
    public static let wakeTailMillis = 60_000

    public struct Input: Equatable, Sendable {
        /// True when either lock, the daily habit lock or night lockdown, should be holding the phone.
        public var lockShouldBeActive: Bool
        /// False when usage access or the overlay permission is off; the service handles that.
        public var lockPermissionsGranted: Bool
        public var heartbeatMillis: Int
        public var nowMillis: Int
        /// False before the service has ever run, when there is no window to judge.
        public var everHeartbeat: Bool
        /// Moments the phone was genuinely in use: screen on, unlocked, not KEPT's own UI.
        public var screenInUseAtMillis: [Int]
        /// A package the lock would have blocked was resumed in the window.
        public var lockedAppResumedDuringWindow: Bool
        /// The earliest moment evidence may come from: the later of `heartbeatMillis` and the start
        /// of the lock window being judged (issue #2).
        ///
        /// Usage is queried over `[heartbeat, now]`, and a heartbeat can be much older
        /// than the window: the service stops at 23:00 when last night's window closed, the phone is
        /// used all evening, and a watchdog run after this morning's window opens would otherwise
        /// find yesterday's screen-on events and mark *today* unprotected. Defaults to
        /// `heartbeatMillis`, so a caller with no window to clamp to keeps the old behaviour.
        public var evidenceFromMillis: Int
        /// True when the daily habit lock (window open, a habit undone, no break) should be active.
        /// Only that lock can turn a dead service into a gap (issue #164): night lockdown is
        /// optional and no part of the habit promise, so a service frozen at 2 am inside the night
        /// window alone is restarted and nothing is recorded against the day. Defaults to
        /// `lockShouldBeActive`, which is the whole answer wherever night lockdown plays no part.
        public var dailyLockActive: Bool

        /// `evidenceFromMillis` left out (nil) takes `heartbeatMillis`; `dailyLockActive` left out
        /// (nil) takes `lockShouldBeActive`.
        public init(
            lockShouldBeActive: Bool,
            lockPermissionsGranted: Bool,
            heartbeatMillis: Int,
            nowMillis: Int,
            everHeartbeat: Bool,
            screenInUseAtMillis: [Int],
            lockedAppResumedDuringWindow: Bool,
            evidenceFromMillis: Int? = nil,
            dailyLockActive: Bool? = nil
        ) {
            self.lockShouldBeActive = lockShouldBeActive
            self.lockPermissionsGranted = lockPermissionsGranted
            self.heartbeatMillis = heartbeatMillis
            self.nowMillis = nowMillis
            self.everHeartbeat = everHeartbeat
            self.screenInUseAtMillis = screenInUseAtMillis
            self.lockedAppResumedDuringWindow = lockedAppResumedDuringWindow
            self.evidenceFromMillis = evidenceFromMillis ?? heartbeatMillis
            self.dailyLockActive = dailyLockActive ?? lockShouldBeActive
        }

        public var heartbeatAgeMillis: Int { nowMillis - heartbeatMillis }
        public var stale: Bool { everHeartbeat && heartbeatAgeMillis > GapRules.staleAfterMillis }

        /// The lower bound evidence is judged against: never earlier than the heartbeat.
        public var evidenceFloorMillis: Int { max(heartbeatMillis, evidenceFromMillis) }

        /// Use that actually falls inside the window being judged. A probe can hand back events
        /// from outside `[floor, now]` — the query is inclusive at its edges and an OEM can stamp
        /// an event a little late — and an out-of-window event must never decide a day.
        public var useInWindow: [Int] {
            screenInUseAtMillis.filter { $0 >= evidenceFloorMillis && $0 <= nowMillis }
        }

        /// Use old enough that it cannot be the wake that let this check run.
        public var inUseBeforeWakeTail: Bool {
            useInWindow.contains { $0 <= nowMillis - GapRules.wakeTailMillis }
        }

        /// The phone was used, but only in the last moments of the window.
        public var inUseOnlyAtWakeTail: Bool { !useInWindow.isEmpty && !inUseBeforeWakeTail }
    }

    public enum Verdict: CaseIterable, Sendable {
        case lockNotDue
        case permissionMissing
        case noHeartbeatYet
        case serviceAlive
        case dozeNotAGap

        /// The only use was the wake that triggered this check. Restart, do not blame the day.
        case wokeAtEndNotAGap

        /// Stale while only night lockdown holds the phone. Restart, never a gap (issue #164).
        case nightOnlyNotAGap
        case gapScreenOn
        case gapLockedAppUsed

        public var isGap: Bool {
            switch self {
            case .gapScreenOn, .gapLockedAppUsed: true
            default: false
            }
        }

        public var reason: String {
            switch self {
            case .gapScreenOn: "The lock was off while you were using the phone"
            case .gapLockedAppUsed: "A locked app was opened while the lock was off"
            default: ""
            }
        }

        /// True when the service should be restarted, whether or not the day is marked.
        public var serviceLooksDead: Bool {
            self == .dozeNotAGap || self == .wokeAtEndNotAGap || self == .nightOnlyNotAGap || isGap
        }
    }

    public static func evaluate(_ input: Input) -> Verdict {
        if !input.lockShouldBeActive { return .lockNotDue }
        if !input.lockPermissionsGranted { return .permissionMissing }
        if !input.everHeartbeat { return .noHeartbeatYet }
        if !input.stale { return .serviceAlive }
        if !input.dailyLockActive { return .nightOnlyNotAGap }
        if input.lockedAppResumedDuringWindow { return .gapLockedAppUsed }
        if input.inUseBeforeWakeTail { return .gapScreenOn }
        if input.inUseOnlyAtWakeTail { return .wokeAtEndNotAGap }
        return .dozeNotAGap
    }
}

/// The watcher service's own gap: a lock permission is off while the daily habit lock should be
/// holding. The service calls `step` on every tick and keeps `Step.openSince` for the next one.
///
/// Only the daily habit lock can open a gap or keep one open (issue #164). Night lockdown goes on
/// holding the phone after the daily lock ends, with the permission possibly still off, so the gap
/// is closed on the first tick where the daily lock is no longer active rather than when the
/// permission comes back: otherwise a night-only stretch would be filed as a gap on the new day.
/// If the daily lock becomes active again with the permission still off, a fresh gap starts there.
public enum PermissionGap {
    /// A finished gap, ready to be recorded.
    public struct Closed: Equatable, Sendable {
        public var startMillis: Int
        public var endMillis: Int

        public init(startMillis: Int, endMillis: Int) {
            self.startMillis = startMillis
            self.endMillis = endMillis
        }
    }

    public struct Step: Equatable, Sendable {
        /// Start of the gap still running after this tick, or nil when none is.
        public var openSince: Int?
        /// The gap this tick ended, or nil.
        public var closed: Closed?

        public init(openSince: Int?, closed: Closed?) {
            self.openSince = openSince
            self.closed = closed
        }
    }

    public static func step(openSince: Int?, dailyLockActive: Bool, permissionsGranted: Bool, now: Int) -> Step {
        let shouldBeOpen = dailyLockActive && !permissionsGranted
        if shouldBeOpen { return Step(openSince: openSince ?? now, closed: nil) }
        return Step(openSince: nil, closed: openSince.map { Closed(startMillis: $0, endMillis: now) })
    }
}
