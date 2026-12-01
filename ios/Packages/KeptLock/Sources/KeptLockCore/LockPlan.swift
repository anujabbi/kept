import Foundation
import KeptCore
import KeptData

/// Whether KEPT may use Screen Time, as far as the process asking can tell.
public enum ScreenTimeAccess: CaseIterable, Sendable {
    case granted

    /// Never given, refused, or taken away in Settings: nothing KEPT asks Screen Time for holds.
    case off

    /// The answer cannot be trusted. An extension reads "not asked yet" for a moment after it
    /// starts, whatever the truth is; a day must not be marked on that.
    case unknown
}

/// What should be true right now, worked out from the stored state and the clock.
///
/// On Android a service looks every second at which app is in front and asks `LockPolicy` whether
/// to cover it. On iPhone the system does the covering, so the same rules are asked once, here,
/// whenever something changed, and the answer is handed to Screen Time (`LockEnforcer`).
public struct LockPlan: Equatable, Sendable {
    /// A protection gap to record: Screen Time access is off while the daily lock is due.
    public struct Gap: Equatable, Sendable {
        public var startMillis: Int
        public var endMillis: Int
        public var reason: String

        public init(startMillis: Int, endMillis: Int, reason: String) {
            self.startMillis = startMillis
            self.endMillis = endMillis
            self.reason = reason
        }
    }

    /// Which lock holds the phone, or nil when the apps are open. Night's when both hold.
    public var reason: LockReason?
    /// When the running break ends, if a lock would hold without it: the lock is paused, not over.
    public var pausedUntil: Instant?
    /// The daily lock alone (habits and must-do sessions), which is what a protection gap is
    /// judged by. True under night lockdown too when both hold.
    public var dailyLockActive: Bool
    /// Which face the shield and the in-app Locked screen show.
    public var kind: LockScreenKind
    /// What the shield says.
    public var face: ShieldFace
    /// The gap to record now, or nil.
    public var gap: Gap?
    /// The Screen Time schedules that must exist.
    public var schedules: [LockSchedule]
    /// The next moment this answer can change with nothing new stored: a window opening or
    /// closing, the running break ending, or midnight, when a new day's habits start undone.
    /// Nil before onboarding is done.
    public var nextChange: Instant?

    public init(
        reason: LockReason?,
        pausedUntil: Instant?,
        dailyLockActive: Bool,
        kind: LockScreenKind,
        face: ShieldFace,
        gap: Gap?,
        schedules: [LockSchedule],
        nextChange: Instant? = nil
    ) {
        self.reason = reason
        self.pausedUntil = pausedUntil
        self.dailyLockActive = dailyLockActive
        self.kind = kind
        self.face = face
        self.gap = gap
        self.schedules = schedules
        self.nextChange = nextChange
    }

    /// The shield is up: a lock holds and no break is running.
    public var shielded: Bool { reason != nil }
}

public enum LockPlanner {
    /// The plan for `state` at `now`, a clock in `zone`.
    ///
    /// Every rule is `LockPolicy`'s and its neighbours'; nothing about windows, breaks or faces
    /// is decided here a second time.
    public static func plan(state: LockState, now: Instant, zone: TimeZone, access: ScreenTimeAccess) -> LockPlan {
        let localTime = now.toLocalTime(zone: zone)
        let snapshot = state.snapshot(hardAllowlist: [], launchable: nil)
        let reason = LockPolicy.lockReason(now: now, localTime: localTime, s: snapshot)
        let dailyLockActive = LockPolicy.isDailyLockActive(now: now, localTime: localTime, s: snapshot)

        // The break pause: nothing holds now, and something would with the break taken away.
        var withoutBreak = snapshot
        withoutBreak.breakActiveUntil = nil
        let paused = reason == nil && LockPolicy.isLockActive(now: now, localTime: localTime, s: withoutBreak)

        let kind = LockScreenKind.of(
            night: reason == .night,
            habitsIncomplete: state.habitsIncomplete,
            weeklyMustDoIncomplete: state.weeklyMustDoIncomplete
        )

        return LockPlan(
            reason: reason,
            pausedUntil: paused ? state.breakActiveUntil : nil,
            dailyLockActive: dailyLockActive,
            kind: kind,
            face: ShieldFace.of(kind: kind, state: state),
            gap: gap(state: state, dailyLockActive: dailyLockActive, access: access, now: now),
            schedules: LockSchedules.of(settings: state.settings, breakActiveUntil: state.breakActiveUntil, now: now, zone: zone),
            nextChange: nextChange(state: state, now: now, zone: zone)
        )
    }

    /// The earliest of: the next time the clock reads the lock start, the give-up time, either
    /// end of the night window (when night lockdown is on) or midnight, and the end of the
    /// running break. These are the moments the schedules wake the monitor for.
    static func nextChange(state: LockState, now: Instant, zone: TimeZone) -> Instant? {
        let settings = state.settings
        guard settings.onboardingDone else { return nil }
        var minutes = [0, settings.lockFromMinute, settings.dueMinute]
        if settings.nightLockEnabled { minutes += [settings.nightFromMinute, settings.nightUntilMinute] }
        let today = now.toLocalDate(zone: zone)
        var moments = minutes.flatMap { minute in
            [today, today.plusDays(1)].map { $0.atTime(minute / 60, minute % 60).toInstant(zone: zone) }
        }
        if let breakActiveUntil = state.breakActiveUntil { moments.append(breakActiveUntil) }
        return moments.filter { $0.isAfter(now) }.min()
    }

    /// A gap opens under `PermissionGap`'s rule: the daily lock is due and the lock's permission
    /// is off. Night lockdown alone never opens one (issue #164), and nor does a break, because
    /// the daily lock is not due during either.
    ///
    /// Android times the gap tick by tick and records it when it closes. Nothing ticks on an
    /// iPhone, and with access off the monitor may never be woken again, so the gap is recorded
    /// the moment it is seen, once: a day already marked (`unprotectedToday`) is not marked
    /// again. Its start and end are both that moment; only its existence is read back.
    static func gap(state: LockState, dailyLockActive: Bool, access: ScreenTimeAccess, now: Instant) -> LockPlan.Gap? {
        let millis = now.toEpochMilli()
        let step = PermissionGap.step(openSince: nil, dailyLockActive: dailyLockActive, permissionsGranted: access != .off, now: millis)
        guard step.openSince != nil, !state.unprotectedToday else { return nil }
        return LockPlan.Gap(startMillis: millis, endMillis: millis, reason: IPhoneCopy.screenTimeOffReason)
    }
}
