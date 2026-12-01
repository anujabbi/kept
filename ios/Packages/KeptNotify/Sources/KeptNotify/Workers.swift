// Port of core/work/Workers.kt: the reminder alarms (`WorkScheduler.scheduleReminders` and
// `AlarmReceiver`). The rest of that file is Android's background work, which the iPhone does
// another way: the rollover runs on every foreground and in the monitor extension, the watchdog
// and the service restarts have nothing to watch, since Apple's shield holds the lock.

import Foundation
import KeptAnalytics
import KeptCore
import KeptData
import os

/// Which rungs of the reminder ladder to hand to the system, and what each will say (issue #9).
///
/// Android arms one alarm per rung and words the reminder when the alarm fires. iOS runs nothing
/// of KEPT's at that moment: a notification is handed over ahead of time with its words fixed. So
/// the rungs are decided here from the state as it stands now, and decided again after every
/// change (`ReminderScheduler.rescheduleAll`). Pure, so every case is decidable without a store or
/// a notification centre.
public enum ReminderSchedule {
    /// The state the rungs are worded from.
    public struct State: Equatable, Sendable {
        public var onboardingDone: Bool
        public var remindersEnabled: Bool
        public var lockFromMinute: Int
        public var dueMinute: Int
        /// Every active habit, in display order.
        public var habits: [ReminderPlan.Habit]
        /// Those of `habits` not ticked today.
        public var remaining: [ReminderPlan.Habit]
        public var streakDays: Int

        public init(
            onboardingDone: Bool,
            remindersEnabled: Bool,
            lockFromMinute: Int,
            dueMinute: Int,
            habits: [ReminderPlan.Habit],
            remaining: [ReminderPlan.Habit],
            streakDays: Int
        ) {
            self.onboardingDone = onboardingDone
            self.remindersEnabled = remindersEnabled
            self.lockFromMinute = lockFromMinute
            self.dueMinute = dueMinute
            self.habits = habits
            self.remaining = remaining
            self.streakDays = streakDays
        }
    }

    /// One reminder to schedule.
    public struct Rung: Equatable, Sendable {
        public var kind: ReminderKind
        /// The day whose lock window it belongs to. With a window that wraps past midnight, the
        /// later rungs fire on the morning after.
        public var day: LocalDate
        public var at: Instant
        public var title: String
        public var body: String
        public var actions: [ReminderPlan.Action]
        public var openApp: Bool

        public init(kind: ReminderKind, day: LocalDate, at: Instant, title: String, body: String, actions: [ReminderPlan.Action], openApp: Bool) {
            self.kind = kind
            self.day = day
            self.at = at
            self.title = title
            self.body = body
            self.actions = actions
            self.openApp = openApp
        }
    }

    /// The rungs strictly after `now`, earliest first: what is left of the ladder under way, and
    /// the whole ladder of each of the next `daysAhead` days, so reminders keep arriving when
    /// KEPT is not opened.
    ///
    /// Each is put to `ReminderPlan.decide` as it would be when it fires, with what can be known
    /// now:
    /// - A rung that fires later today counts the habits not ticked yet and names today's streak.
    ///   With none left there is no rung: the day is done.
    /// - A rung that fires on a later date counts every habit, since none of that day's can be
    ///   ticked before KEPT runs again and words the rungs afresh. The streak it will find is not
    ///   known (a rollover lies in between), so it is worded as with no streak ("Sprig is
    ///   waiting."), which is never untrue. The morning rung names no streak at all.
    ///
    /// Nothing when reminders are off, before onboarding is done, or with no habits.
    public static func rungs(now: Instant, today: LocalDate, zone: TimeZone, state: State, daysAhead: Int = 1) -> [Rung] {
        if !state.onboardingDone || !state.remindersEnabled { return [] }
        var rungs: [Rung] = []
        // Yesterday's ladder too, because a wrapping window's later rungs fall on the morning
        // after the day they belong to.
        for offset in -1...max(daysAhead, 0) {
            let day = today.plusDays(offset)
            for step in ReminderLadder.stepsFor(date: day, lockFromMinute: state.lockFromMinute, dueMinute: state.dueMinute, zone: zone) {
                if !step.at.isAfter(now) { continue }
                let firesToday = step.at.toLocalDate(zone: zone) == today
                let decision = ReminderPlan.decide(
                    kind: step.kind,
                    onboardingDone: state.onboardingDone,
                    remindersEnabled: state.remindersEnabled,
                    remaining: firesToday ? state.remaining : state.habits,
                    totalHabits: state.habits.count,
                    // The give-up moment a rung races is its own ladder's, so this is the minutes
                    // the poster would measure with `ReminderLadder.deadlineAhead` when it fires.
                    minutesLeft: step.minutesBeforeDue,
                    streakDays: firesToday ? state.streakDays : 0,
                    dueMinute: state.dueMinute
                )
                if case .post(let title, let body, let actions, let openApp) = decision {
                    rungs.append(Rung(kind: step.kind, day: day, at: step.at, title: title, body: body, actions: actions, openApp: openApp))
                }
            }
        }
        return rungs.sorted { $0.at < $1.at }
    }
}

/// A rung handed to the system, remembered until it can be reported as fired.
public struct ScheduledRung: Equatable, Sendable {
    /// `ReminderKind.eventValue`.
    public var kind: String
    /// When it fires, in epoch milliseconds.
    public var at: Int

    public init(kind: String, at: Int) {
        self.kind = kind
        self.at = at
    }
}

/// Where the scheduled rungs are remembered between runs of KEPT.
///
/// Android reports `reminder_fired` from the alarm that shows the reminder. iOS shows a scheduled
/// notification without telling the app, so the scheduler writes down what it handed over, and
/// the next time it runs, every rung whose time has passed did fire: any change before that time
/// would have replaced the list.
public protocol ReminderLedger: Sendable {
    func load() -> [ScheduledRung]
    func save(_ rungs: [ScheduledRung])
}

/// The ledger in `UserDefaults`: the App Group's by default, so the app and an extension that
/// reschedules keep one list.
public struct DefaultsReminderLedger: ReminderLedger {
    public static let key = "kept.notify.scheduled_reminders"

    private let suiteName: String?

    /// `suiteName` nil is the process's own defaults.
    public init(suiteName: String? = AppGroup.id) {
        self.suiteName = suiteName
    }

    /// `UserDefaults` is not `Sendable`, so the suite is opened for each use.
    private var defaults: UserDefaults { suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard }

    public func load() -> [ScheduledRung] {
        (defaults.stringArray(forKey: Self.key) ?? []).compactMap { entry in
            // "before_due=1795600000000"
            let parts = entry.split(separator: "=", maxSplits: 1)
            guard parts.count == 2, let at = Int(parts[1]) else { return nil }
            return ScheduledRung(kind: String(parts[0]), at: at)
        }
    }

    public func save(_ rungs: [ScheduledRung]) {
        defaults.set(rungs.map { "\($0.kind)=\($0.at)" }, forKey: Self.key)
    }
}

/// A ledger that lasts as long as the object: for tests and previews.
public final class MemoryReminderLedger: ReminderLedger {
    private let rungs: OSAllocatedUnfairLock<[ScheduledRung]>

    public init(_ rungs: [ScheduledRung] = []) {
        self.rungs = OSAllocatedUnfairLock(initialState: rungs)
    }

    public func load() -> [ScheduledRung] { rungs.withLock { $0 } }
    public func save(_ rungs: [ScheduledRung]) { self.rungs.withLock { $0 = rungs } }
}

/// Keeps the reminders waiting with the system in line with the stored state (issue #9): the
/// iPhone's `WorkScheduler.scheduleReminders`, and the `ReminderScheduling` the app shell calls
/// after every tick, undo, settings change, day change and foreground.
///
/// Runs one at a time, in the order asked, and a run that has started finishes even if the
/// caller's task is cancelled.
public actor ReminderScheduler: ReminderScheduling {
    /// The most rungs remembered for a process that cannot report them (an extension).
    static let ledgerLimit = 64

    private static let log = Logger(subsystem: "com.zenai.kept.ios", category: "ReminderScheduler")

    private let habits: HabitRepository
    private let prefs: KeptPreferences
    private let notifications: KeptNotifications
    private let time: TimeSource
    private let analytics: (any Analytics)?
    private let ledger: any ReminderLedger
    private let mustDo: MustDoNotifier?
    private let lock: LockRepository?
    private let daysAhead: Int
    private var last: Task<Void, Never>?

    /// - Parameters:
    ///   - analytics: where `reminder_fired` goes. Nil in a process with no analytics (an
    ///     extension): the rungs that fired stay in the ledger for the app to report.
    ///   - mustDo, lock: given both, every `rescheduleAll` also posts and takes down the weekly
    ///     goals' must-do notifications, which Android's lock service does from its tick. They
    ///     are not gated by the Reminders switch.
    ///   - daysAhead: how many days after today get their ladder scheduled ahead.
    public init(
        habits: HabitRepository,
        prefs: KeptPreferences,
        notifications: KeptNotifications,
        time: TimeSource,
        analytics: (any Analytics)? = nil,
        ledger: any ReminderLedger = DefaultsReminderLedger(),
        mustDo: MustDoNotifier? = nil,
        lock: LockRepository? = nil,
        daysAhead: Int = 1
    ) {
        self.habits = habits
        self.prefs = prefs
        self.notifications = notifications
        self.time = time
        self.analytics = analytics
        self.ledger = ledger
        self.mustDo = mustDo
        self.lock = lock
        self.daysAhead = daysAhead
    }

    public func rescheduleAll() async {
        await inTurn {
            do {
                try await self.scheduleReminders()
            } catch {
                Self.log.warning("scheduling the reminders failed: \(String(describing: error))")
            }
            await self.checkMustDo()
        }
    }

    /// Removes the rungs still waiting and the reminders showing, for the Reminders switch going
    /// off. A rung that has already fired is still reported.
    public func clear() async {
        await inTurn {
            _ = await self.notifications.setPendingReminders([])
            await self.notifications.clearReminder()
            let now = self.time.nowMillis()
            self.ledger.save(self.ledger.load().filter { $0.at <= now })
        }
    }

    /// Reports `reminder_fired` for the rungs whose time has passed, and changes nothing else. For
    /// the moment KEPT learns that a reminder is out, a tap on it or its arrival over the app, so
    /// that the report comes before whatever the person does next.
    public func reportFired() async {
        await inTurn {
            let now = self.time.now()
            let ahead = self.ledger.load().filter { $0.at > now.toEpochMilli() }
            let unreported = self.reportRungsFired(by: now, allowed: await self.notifications.canPost())
            self.ledger.save(unreported + ahead)
        }
    }

    /// Hands the system the rungs still ahead (issue #9), worded from the state as it stands, and
    /// withdraws the ones it held that are no longer among them. See `ReminderSchedule.rungs` for
    /// which those are. A rung the window has no room for, or whose time has passed, is simply
    /// not there.
    ///
    /// It also tidies what is already showing, which Android does as each alarm fires: a reminder
    /// that is no longer true comes down (reminders off, the habits all done or deleted), and of
    /// several showing only the newest stays.
    private func scheduleReminders() async throws {
        let s = try await prefs.currentSettings()
        let today = try await habits.today()
        let streakDays = try await prefs.currentSprig().streakDays
        let now = time.now()
        let zone = time.zone()
        let date = now.toLocalDate(zone: zone)
        let allowed = await notifications.canPost()

        // The rungs still ahead are dropped from the ledger either way: this run decides them afresh.
        let unreported = reportRungsFired(by: now, allowed: allowed)

        let remaining = today.habits.filter { !$0.isDone }.map { ReminderPlan.Habit($0) }
        let deadline = ReminderLadder.deadlineAhead(now: now, today: date, lockFromMinute: s.lockFromMinute, dueMinute: s.dueMinute, zone: zone)
        let showing = ReminderPlan.decide(
            kind: .beforeDue,
            onboardingDone: s.onboardingDone,
            remindersEnabled: s.remindersEnabled,
            remaining: remaining,
            totalHabits: today.total,
            minutesLeft: now.millisUntil(deadline) / Millis.perMinute,
            streakDays: streakDays,
            dueMinute: s.dueMinute
        )
        if case .skip(clearExisting: true) = showing {
            await notifications.clearReminder()
        } else {
            await notifications.keepNewestReminder()
        }

        // With notifications not allowed nothing is handed over, so nothing is counted as fired;
        // allowing them later is followed by another run.
        let rungs = !allowed ? [] : ReminderSchedule.rungs(
            now: now,
            today: date,
            zone: zone,
            state: ReminderSchedule.State(
                onboardingDone: s.onboardingDone,
                remindersEnabled: s.remindersEnabled,
                lockFromMinute: s.lockFromMinute,
                dueMinute: s.dueMinute,
                habits: today.habits.map { ReminderPlan.Habit($0) },
                remaining: remaining,
                streakDays: streakDays
            ),
            daysAhead: daysAhead
        )
        let scheduled = await notifications.setPendingReminders(rungs.map { Self.request($0, zone: zone) })
        ledger.save(
            unreported + rungs
                .filter { scheduled.contains(KeptNotifications.reminderId(kind: $0.kind, date: $0.day)) }
                .map { ScheduledRung(kind: $0.kind.eventValue, at: $0.at.toEpochMilli()) }
        )
    }

    /// A rung as the notification centre is handed it: its words, its buttons, and its time on
    /// the wall clock.
    static func request(_ rung: ReminderSchedule.Rung, zone: TimeZone) -> (request: NotificationRequest, category: NotificationCategory?) {
        let category = KeptNotifications.reminderCategory(
            actions: rung.actions.map { KeptNotifications.MarkDoneAction(habitId: $0.habitId, label: $0.label) },
            openApp: rung.openApp
        )
        let request = KeptNotifications.reminderRequest(
            kind: rung.kind,
            title: rung.title,
            body: rung.body,
            category: category,
            identifier: KeptNotifications.reminderId(kind: rung.kind, date: rung.day),
            fireAt: rung.at.toLocalDateTime(zone: zone)
        )
        return (request, category)
    }

    /// Reports `reminder_fired` for every remembered rung whose time has passed, and returns the
    /// ones that could not be reported from this process, to be kept.
    private nonisolated func reportRungsFired(by now: Instant, allowed: Bool) -> [ScheduledRung] {
        let fired = ledger.load().filter { $0.at <= now.toEpochMilli() }
        guard let analytics else { return Array(fired.suffix(Self.ledgerLimit)) }
        // Switched off in Settings since they were scheduled: they were not shown.
        if allowed {
            for rung in fired {
                analytics.capture(event: AnalyticsEvents.reminderFired, properties: [AnalyticsProperties.kind: rung.kind])
            }
        }
        return []
    }

    private func checkMustDo() async {
        guard let mustDo, let lock else { return }
        do {
            try await mustDo.check(state: try await lock.currentState(), localTime: time.localTime())
        } catch {
            Self.log.warning("the must-do check failed: \(String(describing: error))")
        }
    }

    /// Runs `work` after everything asked for before it, and returns when it is done.
    private func inTurn(_ work: @escaping @Sendable () async -> Void) async {
        let previous = last
        let task = Task {
            await previous?.value
            await work()
        }
        last = task
        await task.value
    }
}
