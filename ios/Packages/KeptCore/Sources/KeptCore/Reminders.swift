// Port of core/domain/Reminders.kt.

import Foundation

/// The three rungs of the reminder ladder. The string is the PostHog `kind` property.
public enum ReminderKind: CaseIterable, Sendable {
    /// At the lock-window start: "2 things today".
    case morning

    /// Two hours before the give-up time, floored so a short window still leaves room.
    case beforeDue

    /// Half an hour before the give-up time.
    case lastCall

    public var eventValue: String {
        switch self {
        case .morning: "morning"
        case .beforeDue: "before_due"
        case .lastCall: "last_call"
        }
    }
}

/// When each reminder fires (issue #9).
///
/// Every time is derived from `GiveUpTime.instantFor`, never from minute-of-day arithmetic. The old
/// scheduler computed `(dueMinute - 120).coerceAtLeast(lockFromMinute + 30)`, which on a window that
/// wraps midnight (22:00 -> 06:00) resolves to 22:30 — thirty minutes into an eight-hour window,
/// seven and a half hours before the deadline it claimed to be two hours from.
public enum ReminderLadder {
    /// No reminder lands in the first half hour of the window; the morning one just opened it.
    public static let floorAfterStartMillis = Millis.ofMinutes(30)
    public static let beforeDueLeadMillis = Millis.ofHours(2)
    public static let lastCallLeadMillis = Millis.ofMinutes(30)

    public struct Step: Equatable, Sendable {
        public var kind: ReminderKind
        public var at: Instant
        /// Real minutes between `at` and the give-up moment. The copy is phrased from this.
        public var minutesBeforeDue: Int

        public init(kind: ReminderKind, at: Instant, minutesBeforeDue: Int) {
            self.kind = kind
            self.at = at
            self.minutesBeforeDue = minutesBeforeDue
        }
    }

    /// The ladder for the day that starts on `date`, earliest first. A step is dropped when the
    /// window has no room for it: a step at or after the give-up moment is pointless, and two steps
    /// at the same instant would be two notifications in the same second, so a later rung only
    /// survives if it is strictly after the one before it.
    public static func stepsFor(date: LocalDate, lockFromMinute: Int, dueMinute: Int, zone: TimeZone) -> [Step] {
        let start = date.atTime(lockFromMinute / 60, lockFromMinute % 60).toInstant(zone: zone)
        let due = GiveUpTime.instantFor(date: date, lockFromMinute: lockFromMinute, dueMinute: dueMinute, zone: zone)
        let floor = start.plusMillis(floorAfterStartMillis)
        let candidates: [(ReminderKind, Instant)] = [
            (.morning, start),
            (.beforeDue, max(due.minusMillis(beforeDueLeadMillis), floor)),
            (.lastCall, max(due.minusMillis(lastCallLeadMillis), floor)),
        ]
        var kept: [Step] = []
        for (kind, at) in candidates {
            if !at.isBefore(due) { continue }
            if let last = kept.last, !at.isAfter(last.at) { continue }
            kept.append(Step(kind: kind, at: at, minutesBeforeDue: at.millisUntil(due) / Millis.perMinute))
        }
        return kept
    }

    /// The next firing of `kind` strictly after `now`, or nil when the window has no room for that
    /// rung at all. Yesterday is considered too, because a wrapping window's later rungs fall on the
    /// morning after the day they belong to.
    public static func nextFiring(
        kind: ReminderKind,
        now: Instant,
        today: LocalDate,
        lockFromMinute: Int,
        dueMinute: Int,
        zone: TimeZone
    ) -> Step? {
        [today.minusDays(1), today, today.plusDays(1)]
            .flatMap { stepsFor(date: $0, lockFromMinute: lockFromMinute, dueMinute: dueMinute, zone: zone) }
            .filter { $0.kind == kind && $0.at.isAfter(now) }
            .min { $0.at < $1.at }
    }

    /// The give-up moment the user is currently racing. On a wrapping window at 02:00 that is this
    /// morning's 06:00 — the deadline of the day that started last night — not tomorrow's, so the
    /// copy says "4 hours left" rather than "28 hours left".
    public static func deadlineAhead(now: Instant, today: LocalDate, lockFromMinute: Int, dueMinute: Int, zone: TimeZone) -> Instant {
        [today.minusDays(1), today, today.plusDays(1)]
            .map { GiveUpTime.instantFor(date: $0, lockFromMinute: lockFromMinute, dueMinute: dueMinute, zone: zone) }
            .first { $0.isAfter(now) }
            ?? GiveUpTime.instantFor(date: today, lockFromMinute: lockFromMinute, dueMinute: dueMinute, zone: zone)
    }
}

/// Reminder wording. Pure so the copy is testable without a notification centre.
public enum ReminderCopy {
    /// "30 minutes", "2 hours", "1h 45m".
    public static func duration(_ minutes: Int) -> String {
        let m = max(minutes, 1)
        let hours = m / 60
        let rest = m % 60
        if hours == 0 { return m == 1 ? "1 minute" : "\(m) minutes" }
        if rest == 0 { return hours == 1 ? "1 hour" : "\(hours) hours" }
        return "\(hours)h \(rest)m"
    }

    public static func title(kind: ReminderKind, remaining: Int, minutesBeforeDue: Int, streakDays: Int) -> String {
        switch kind {
        case .morning:
            return "\(remaining) thing\(plural(remaining)) today"
        default:
            return "\(duration(minutesBeforeDue)) left. "
                + (streakDays > 0 ? "\(streakDays)-day streak on the line." : "Sprig is waiting.")
        }
    }

    public static func body(kind: ReminderKind, remaining: Int, dueMinute: Int) -> String {
        switch kind {
        case .morning: "Apps lock until they're done. You have until \(dueMinute.minuteOfDayLabel())."
        default: "\(remaining) habit\(plural(remaining)) to go. Apps stay locked until then."
        }
    }

    /// One habit needs no name on its button; several do.
    public static func actionLabel(habitTitle: String, single: Bool) -> String {
        single ? "Mark done" : "Done: \(habitTitle)"
    }

    private static func plural(_ n: Int) -> String { n == 1 ? "" : "s" }
}

/// Which habits get a "Mark done" button. Android draws at most three notification actions, so a
/// fourth habit costs a slot: the first two keep their buttons and the third becomes "Open KEPT".
///
/// **A photo habit never gets one (issue #9).** Its whole point is that the tick costs a photo; a
/// notification button would complete it with no proof at all, from the lock screen, which is a
/// strictly easier path than the one the app offers. Those habits send the user into KEPT instead,
/// where the camera is, so a reminder listing any of them always spends a slot on "Open KEPT".
public enum ReminderActions {
    public static let maxActions = 3

    public struct Plan: Equatable, Sendable {
        public var markDone: [Int]
        public var openApp: Bool

        public init(markDone: [Int], openApp: Bool) {
            self.markDone = markDone
            self.openApp = openApp
        }
    }

    /// `markDoneEligibleIds` are the MANUAL habits still outstanding, in display order.
    /// `hasProofRequiredHabits` is true when at least one outstanding habit needs a photo.
    public static func plan(markDoneEligibleIds: [Int], hasProofRequiredHabits: Bool = false) -> Plan {
        // "Open KEPT" is mandatory when a photo habit is outstanding: without it the reminder would
        // offer no way to finish the day at all.
        let slots = hasProofRequiredHabits ? maxActions - 1 : maxActions
        if markDoneEligibleIds.count <= slots {
            return Plan(markDone: markDoneEligibleIds, openApp: hasProofRequiredHabits)
        }
        return Plan(markDone: Array(markDoneEligibleIds.prefix(maxActions - 1)), openApp: true)
    }
}

/// Whether a reminder should appear at all, and what it says (issue #9).
///
/// Pure, so every skip rule is decidable without a notification centre or any storage. The poster
/// is then only the adapter that gathers the inputs and draws the result.
public enum ReminderPlan {
    /// A habit still outstanding when the reminder fires. `proof` decides whether it may be ticked
    /// from the notification at all: a PHOTO habit cannot, since the notification has no camera.
    public struct Habit: Equatable, Sendable {
        public var id: Int
        public var title: String
        public var proof: ProofType

        public init(id: Int, title: String, proof: ProofType = .manual) {
            self.id = id
            self.title = title
            self.proof = proof
        }
    }

    public struct Action: Equatable, Sendable {
        public var habitId: Int
        public var label: String

        public init(habitId: Int, label: String) {
            self.habitId = habitId
            self.label = label
        }
    }

    public enum Decision: Equatable, Sendable {
        /// Nothing to show. `clearExisting` is true when a reminder already on screen has been made
        /// untrue by this decision and must come down — reminders turned off, the day finished, the
        /// habits deleted, the deadline passed.
        case skip(clearExisting: Bool)

        case post(title: String, body: String, actions: [Action], openApp: Bool)
    }

    public static func decide(
        kind: ReminderKind,
        onboardingDone: Bool,
        remindersEnabled: Bool,
        remaining: [Habit],
        totalHabits: Int,
        minutesLeft: Int,
        streakDays: Int,
        dueMinute: Int
    ) -> Decision {
        if !onboardingDone { return .skip(clearExisting: false) }
        if !remindersEnabled { return .skip(clearExisting: true) }
        if totalHabits == 0 { return .skip(clearExisting: true) }
        if remaining.isEmpty { return .skip(clearExisting: true) }
        // A reminder's whole content is the time still left; past the give-up time there is none,
        // and a notification still claiming minutes would be a lie.
        if minutesLeft <= 0 { return .skip(clearExisting: true) }

        let manual = remaining.filter { $0.proof == .manual }
        let needsProof = remaining.filter { $0.proof != .manual }
        let plan = ReminderActions.plan(markDoneEligibleIds: manual.map(\.id), hasProofRequiredHabits: !needsProof.isEmpty)
        let single = plan.markDone.count == 1 && !plan.openApp
        let actions = plan.markDone.compactMap { id in
            remaining.first { $0.id == id }.map {
                Action(habitId: id, label: ReminderCopy.actionLabel(habitTitle: $0.title, single: single))
            }
        }
        return .post(
            title: ReminderCopy.title(kind: kind, remaining: remaining.count, minutesBeforeDue: minutesLeft, streakDays: streakDays),
            body: ReminderCopy.body(kind: kind, remaining: remaining.count, dueMinute: dueMinute),
            actions: actions,
            openApp: plan.openApp
        )
    }
}
