// Port of core/notify/Reminders.kt.

import Foundation
import KeptAnalytics
import KeptCore
import KeptData
import os

/// Draws one rung of the reminder ladder now (issue #9). The adapter around `ReminderPlan.decide`:
/// it gathers the inputs, and the pure decision says whether to post, what to say, and whether a
/// reminder already on screen has to come down.
///
/// On Android this runs when a rung's alarm fires. iOS runs nothing at that moment, so the rungs
/// are worded ahead by `ReminderScheduler`; what is left for this is the redraw after a "Mark
/// done" button, which happens with KEPT running.
public struct ReminderPoster: Sendable {
    private let habits: HabitRepository
    private let prefs: KeptPreferences
    private let notifications: KeptNotifications
    private let time: TimeSource

    public init(habits: HabitRepository, prefs: KeptPreferences, notifications: KeptNotifications, time: TimeSource) {
        self.habits = habits
        self.prefs = prefs
        self.notifications = notifications
        self.time = time
    }

    /// Returns true when a notification was posted.
    ///
    /// `alertOnce` suppresses the buzz for a redraw, so ticking one habit off four does not sound
    /// like a new reminder. `identifier` is the reminder being redrawn.
    public func post(kind: ReminderKind, alertOnce: Bool = false, identifier: String = KeptNotifications.idReminder) async throws -> Bool {
        let s = try await prefs.currentSettings()
        let today = try await habits.today()
        let now = time.now()
        let deadline = ReminderLadder.deadlineAhead(now: now, today: time.today(), lockFromMinute: s.lockFromMinute, dueMinute: s.dueMinute, zone: time.zone())
        let decision = ReminderPlan.decide(
            kind: kind,
            onboardingDone: s.onboardingDone,
            remindersEnabled: s.remindersEnabled,
            remaining: today.habits.filter { !$0.isDone }.map { ReminderPlan.Habit($0) },
            totalHabits: today.total,
            minutesLeft: now.millisUntil(deadline) / Millis.perMinute,
            streakDays: try await prefs.currentSprig().streakDays,
            dueMinute: s.dueMinute
        )
        switch decision {
        case .skip(let clearExisting):
            if clearExisting { await notifications.clearReminder() }
            return false
        case .post(let title, let body, let actions, let openApp):
            return await notifications.reminder(
                kind: kind,
                title: title,
                body: body,
                actions: actions.map { KeptNotifications.MarkDoneAction(habitId: $0.habitId, label: $0.label) },
                openApp: openApp,
                alertOnce: alertOnce,
                identifier: identifier
            )
        }
    }

    /// iPhone only: takes down every reminder showing but `identifier`, for a rung that has just
    /// arrived and takes their place.
    func keepOnly(_ identifier: String) async {
        await notifications.clearReminder(except: identifier)
    }

    /// Takes down a reminder that a settings change has just made untrue (issue #9). Turning
    /// reminders off cancels the rungs still waiting, but a notification already showing keeps its
    /// live "Mark done" buttons until something removes it.
    public func clear() async {
        await notifications.clearReminder()
    }
}

extension ReminderPlan.Habit {
    /// A habit of today's list as the reminder decision reads it.
    init(_ habit: HabitToday) {
        self.init(id: habit.id, title: habit.habit.title, proof: habit.habit.proofType)
    }
}

/// What the person did with a notification, as iOS reports it.
public struct NotificationResponse: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        /// Tapped the notification itself.
        case open
        /// Swiped it away.
        case dismiss
        /// One of its buttons, by the button's identifier.
        case button(String)
    }

    public var action: Action
    /// The notification it was done to.
    public var request: NotificationRequest

    public init(action: Action, request: NotificationRequest) {
        self.action = action
        self.request = request
    }
}

/// Handles what the person does with a notification: the "Mark done" buttons on a reminder
/// (issue #9), "Open KEPT", and a plain tap.
///
/// Android splits this in two: a BroadcastReceiver ticks the habit with no KEPT screen, and
/// MainActivity reads the route and reports "Open KEPT". iOS hands every response to the app's
/// notification delegate, starting the app in the background for a button that opens nothing, so
/// both halves are here. `HabitActions.complete` is idempotent, so a second tap on a button that
/// is still showing does nothing.
public struct NotificationActionReceiver: Sendable {
    /// The identifier of a "Mark done" button is this, a dot, and the habit's id.
    public static let actionMarkDone = "kept.action.MARK_DONE"
    public static let actionOpenKept = "kept.action.OPEN_KEPT"

    public static func markDoneAction(_ habitId: Int) -> String { "\(actionMarkDone).\(habitId)" }

    /// The habit a "Mark done" button's identifier names, or nil for any other button.
    public static func habitId(action: String) -> Int? {
        let prefix = actionMarkDone + "."
        return action.hasPrefix(prefix) ? Int(action.dropFirst(prefix.count)) : nil
    }

    private static let log = Logger(subsystem: "com.zenai.kept.ios", category: "NotifActionReceiver")

    private let actions: HabitActions
    private let poster: ReminderPoster
    private let analytics: any Analytics
    private let habits: HabitRepository
    private let lock: any LockEnforcing
    private let reminders: ReminderScheduler

    /// `lock` and `reminders` have no counterpart on Android, where the lock service notices a
    /// tick within a second and the next alarm words itself. Here the shields are lifted and the
    /// rungs still waiting are worded again as part of handling the button.
    public init(
        actions: HabitActions,
        poster: ReminderPoster,
        analytics: any Analytics,
        habits: HabitRepository,
        lock: any LockEnforcing,
        reminders: ReminderScheduler
    ) {
        self.actions = actions
        self.poster = poster
        self.analytics = analytics
        self.habits = habits
        self.lock = lock
        self.reminders = reminders
    }

    /// A rung arrived with KEPT in front, where the app is told of it: the reminders it follows
    /// come down, as Android's one reminder id makes them, and it is reported as fired.
    public func onReminderShown(_ identifier: String) async {
        await poster.keepOnly(identifier)
        await reminders.reportFired()
    }

    /// Returns the screen to show, or nil when there is none: a "Mark done" button does its work
    /// here, in the background, and a dismissal asks for nothing.
    public func onReceive(_ response: NotificationResponse) async -> NotificationRoute? {
        let kindValue = response.request.userInfo[KeptNotifications.extraReminderKind]
        let kind = ReminderKind.allCases.first { $0.eventValue == kindValue }
        // A reminder the person is answering has fired; that is reported before the answer is.
        if KeptNotifications.isReminder(response.request.identifier) { await reminders.reportFired() }
        switch response.action {
        case .dismiss:
            return nil
        case .open:
            // Every KEPT notification names its route; one that does not opens Home.
            return NotificationRoute.parse(response.request.userInfo) ?? .home
        case .button(Self.actionOpenKept):
            // "Open KEPT" on a reminder. Reported only for a reminder that says which rung it is.
            if let kind {
                analytics.capture(
                    event: AnalyticsEvents.reminderActionTapped,
                    properties: [AnalyticsProperties.kind: kind.eventValue, AnalyticsProperties.action: AnalyticsValues.Action.openApp]
                )
            }
            return .home
        case .button(let identifier):
            guard let habitId = Self.habitId(action: identifier), habitId > 0 else { return nil }
            await markDone(habitId: habitId, kind: kind ?? .beforeDue, identifier: response.request.identifier)
            return nil
        }
    }

    private func markDone(habitId: Int, kind: ReminderKind, identifier: String) async {
        // A notification tap must never crash the app, or leave the system waiting: a failure in
        // here — a database error, a habit deleted between the draw and the tap — is logged.
        do {
            // Belt and braces behind `ReminderActions.plan`, which never draws a button for a
            // photo habit: a notification already showing when the habit was edited to PHOTO would
            // otherwise tick it with no proof. Redraw and stop.
            let outstanding = try await habits.today().habits.first { $0.id == habitId }
            if let outstanding, outstanding.habit.proofType != .manual {
                Self.log.warning("ignoring mark-done for a habit that needs photo proof")
                _ = try await poster.post(kind: kind, alertOnce: true, identifier: identifier)
                return
            }
            analytics.capture(
                event: AnalyticsEvents.reminderActionTapped,
                properties: [AnalyticsProperties.kind: kind.eventValue, AnalyticsProperties.action: AnalyticsValues.Action.markDone]
            )
            do {
                _ = try await actions.complete(habitId: habitId, source: .notification)
            } catch {
                // `complete` can throw after the tick is stored, so the lock and the reminders are
                // brought in line with the store whatever it reported.
                Self.log.warning("mark-done action failed for habit \(habitId): \(String(describing: error))")
            }
            await lock.refresh()
            await reminders.rescheduleAll()
            // Either the day is done, and the decision clears the reminder, or the buttons have to
            // lose the habit that was just ticked.
            _ = try await poster.post(kind: kind, alertOnce: true, identifier: identifier)
        } catch {
            Self.log.warning("mark-done action failed for habit \(habitId): \(String(describing: error))")
        }
    }
}
