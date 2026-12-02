// Port of core/notify/KeptNotifications.kt.

import Foundation
import KeptCore
import KeptData

/// Every notification KEPT shows, and the one place that talks to the notification centre.
///
/// Not carried over from Android, which needs them for its lock service: the ongoing lock
/// notification, "Lock is off" and "Turning the lock back on" (`CH_LOCK`, `ID_LOCK`,
/// `ID_LOCK_OFF`, `ID_RESTART`). Apple's shield holds the lock with no process of KEPT's running.
///
/// A value with one reference in it, so the app, the monitor extension and the shield extension
/// each build their own for nothing.
public struct KeptNotifications: Sendable {
    /// Android's channels, kept as the two ways a notification arrives: the recap channel sounds
    /// and waits in Notification Centre, the reminder channel also shows a banner over KEPT.
    /// Carried in `userInfo` under `extraChannel`; see `presentation`.
    public static let chRecap = "kept_recap"
    public static let chReminder = "kept_reminder"

    // A notification with the identifier of one already showing replaces it, as Android's fixed
    // integer ids do.
    public static let idRecap = "kept.recap"
    /// The reminder ladder: the identifier of a reminder posted now, the stem of each scheduled
    /// rung's (`reminderId`), and the thread they are stacked under.
    public static let idReminder = "kept.reminder"
    public static let idProtection = "kept.protection"
    public static let idDayDone = "kept.day_done"
    /// A weekly goal's must-do notification is `idMustDoBase` followed by the goal id: one per
    /// goal (issue #165).
    public static let idMustDoBase = "kept.must_do."
    /// iPhone only: "Tap to open KEPT", posted from Apple's shield.
    public static let idOpenKept = "kept.open_kept"

    public static let extraRoute = NotificationRoute.userInfoKey

    /// The `ReminderKind` a reminder belongs to, as its `eventValue`. One constant, shared by the
    /// rung as it is scheduled and the handler of its buttons (issue #9).
    public static let extraReminderKind = "reminder_kind"
    /// `chRecap` or `chReminder`.
    public static let extraChannel = "channel"
    /// Present on a reminder redrawn after one of its buttons was used: update, do not buzz again.
    public static let extraAlertOnce = "alert_once"

    /// The stem of the identifier of every set of reminder buttons (`reminderCategory`).
    public static let categoryReminder = "kept.reminder."

    /// One "Mark done" button on a reminder.
    public struct MarkDoneAction: Equatable, Sendable {
        public var habitId: Int
        public var label: String

        public init(habitId: Int, label: String) {
            self.habitId = habitId
            self.label = label
        }
    }

    private let center: any NotificationCenterPort

    public init(center: any NotificationCenterPort = SystemNotificationCenter()) {
        self.center = center
    }

    public func canPost() async -> Bool {
        await center.authorizationStatus().allowsPosting
    }

    /// iPhone only: where the permission stands, for the permissions page to tell "not asked yet"
    /// from "refused" (the system asks once; after a no, only Settings changes it).
    public func authorization() async -> NotificationAuthorization {
        await center.authorizationStatus()
    }

    /// iPhone only: puts the system's question if it has not been asked. True when notifications
    /// are allowed afterwards.
    public func requestPermission() async -> Bool {
        await center.requestAuthorization()
    }

    private static func base(channel: String, id: String, title: String, body: String, route: NotificationRoute) -> NotificationRequest {
        NotificationRequest(
            identifier: id,
            title: title,
            body: body,
            userInfo: [extraRoute: route.value, extraChannel: channel],
            threadIdentifier: id
        )
    }

    /// Returns false when the notification could not be posted (permission not granted).
    private func post(_ request: NotificationRequest) async -> Bool {
        if !(await canPost()) { return false }
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    // MARK: - Recap

    public func recap(summary: RolloverEngine.DaySummary, unlocks: [RolloverEngine.Unlock]) async {
        _ = await post(Self.recapRequest(summary: summary, unlocks: unlocks))
    }

    public static func recapRequest(summary: RolloverEngine.DaySummary, unlocks: [RolloverEngine.Unlock]) -> NotificationRequest {
        let title: String
        if let last = unlocks.last {
            title = "Sprig evolved into \(last.form.displayName)"
        } else if summary.hollow {
            title = "The lock was off. Streak held at \(summary.streakEnd)"
        } else if summary.countedForStreak {
            title = "Yesterday's promise was kept"
        } else if summary.shieldConsumed {
            title = "Shield used. Streak held at \(summary.streakEnd)"
        } else if summary.streakReset {
            title = "Streak reset. Today is a fresh start"
        } else {
            title = "Yesterday, wrapped up"
        }
        let body = "\(summary.habitsDone) of \(summary.habitsTotal) habits · \(summary.streakEnd) day streak"
        return base(channel: chRecap, id: idRecap, title: title, body: body, route: .recap)
    }

    // MARK: - Reminders

    /// A rung of the reminder ladder (issue #9), shown now. Each remaining habit carries a "Mark
    /// done" action that completes it without opening KEPT; past three habits the last slot
    /// becomes "Open KEPT", because Android draws no more than three actions.
    ///
    /// It takes the place of any reminder already showing, as Android's one reminder id makes it.
    /// `identifier` is the reminder to redraw; the rungs scheduled ahead go through
    /// `setPendingReminders`.
    public func reminder(
        kind: ReminderKind,
        title: String,
        body: String,
        actions: [MarkDoneAction] = [],
        openApp: Bool = false,
        /// True for a redraw after a habit was ticked from the buttons: update, do not buzz again.
        alertOnce: Bool = false,
        identifier: String = KeptNotifications.idReminder
    ) async -> Bool {
        if !(await canPost()) { return false }
        let category = Self.reminderCategory(actions: actions, openApp: openApp)
        let request = Self.reminderRequest(
            kind: kind, title: title, body: body, category: category, alertOnce: alertOnce, identifier: identifier, fireAt: nil
        )
        if let category { await register([category]) }
        await clearReminder(except: identifier)
        return await post(request)
    }

    /// A reminder as the centre is handed it: shown now, or at `fireAt` for a rung scheduled ahead.
    public static func reminderRequest(
        kind: ReminderKind,
        title: String,
        body: String,
        category: NotificationCategory?,
        alertOnce: Bool = false,
        identifier: String,
        fireAt: LocalDateTime?
    ) -> NotificationRequest {
        var request = base(channel: chReminder, id: identifier, title: title, body: body, route: .home)
        request.userInfo[extraReminderKind] = kind.eventValue
        request.categoryIdentifier = category?.identifier ?? ""
        request.threadIdentifier = idReminder
        request.fireAt = fireAt
        if alertOnce {
            request.userInfo[extraAlertOnce] = "1"
            request.sound = false
            request.interruption = .passive
        }
        return request
    }

    /// The buttons of a reminder, or nil for one with none. iOS registers a set of buttons under a
    /// name before any notification can use it, and these change with the habits, so the name is
    /// made from the buttons themselves: the same buttons always give the same category.
    public static func reminderCategory(actions: [MarkDoneAction], openApp: Bool) -> NotificationCategory? {
        var buttons = actions.map {
            NotificationAction(identifier: NotificationActionReceiver.markDoneAction($0.habitId), title: $0.label)
        }
        if openApp {
            buttons.append(NotificationAction(identifier: NotificationActionReceiver.actionOpenKept, title: "Open KEPT", foreground: true))
        }
        if buttons.isEmpty { return nil }
        let described = buttons.map { "\($0.identifier)\u{1F}\($0.title)" }.joined(separator: "\u{1E}")
        return NotificationCategory(identifier: categoryReminder + stableHash(described), actions: buttons)
    }

    /// The identifier of the rung of `kind` in the ladder of the day whose lock window starts on
    /// `date`.
    public static func reminderId(kind: ReminderKind, date: LocalDate) -> String {
        "\(idReminder).\(kind.eventValue).\(date.description)"
    }

    public static func isReminder(_ identifier: String) -> Bool {
        identifier == idReminder || identifier.hasPrefix(idReminder + ".")
    }

    /// Takes every reminder out of Notification Centre. The rungs still waiting are not touched.
    public func clearReminder() async {
        await clearReminder(except: nil)
    }

    /// iPhone only: takes down every reminder but `identifier`. Each rung waits under its own
    /// identifier, so the system cannot replace the last one with the next as Android's single id
    /// does; this is called for it whenever KEPT is running.
    public func clearReminder(except identifier: String?) async {
        let showing = await deliveredReminders().map(\.request.identifier).filter { $0 != identifier }
        if !showing.isEmpty { await center.removeDelivered(showing) }
    }

    /// iPhone only: leaves the newest reminder in Notification Centre and takes down the older ones.
    public func keepNewestReminder() async {
        let showing = await deliveredReminders()
        guard showing.count > 1, let newest = showing.max(by: { $0.date < $1.date }) else { return }
        await clearReminder(except: newest.request.identifier)
    }

    /// The reminders in Notification Centre.
    public func deliveredReminders() async -> [DeliveredNotification] {
        await center.deliveredNotifications().filter { Self.isReminder($0.request.identifier) }
    }

    /// The rungs waiting for their time.
    public func pendingReminders() async -> [NotificationRequest] {
        await center.pendingRequests().filter { Self.isReminder($0.identifier) }
    }

    /// iPhone only: makes the rungs waiting with the system exactly `rungs`, each with its
    /// buttons. A rung that is already waiting unchanged is left alone, so calling this often
    /// never drops one that is about to fire. Returns the identifiers now waiting.
    public func setPendingReminders(_ rungs: [(request: NotificationRequest, category: NotificationCategory?)]) async -> Set<String> {
        let waiting = await pendingReminders()
        let wanted = Set(rungs.map(\.request.identifier))
        let stale = waiting.map(\.identifier).filter { !wanted.contains($0) }
        if !stale.isEmpty { await center.removePending(stale) }

        var scheduled: Set<String> = []
        if !rungs.isEmpty { await register(Set(rungs.compactMap(\.category))) }
        for rung in rungs {
            if waiting.contains(rung.request) {
                scheduled.insert(rung.request.identifier)
            } else if (try? await center.add(rung.request)) != nil {
                scheduled.insert(rung.request.identifier)
            } else {
                // Refused: better no rung than the one it was to replace, with words gone stale.
                await center.removePending([rung.request.identifier])
            }
        }
        await pruneReminderCategories()
        return scheduled
    }

    /// Adds `categories` to the registered ones.
    private func register(_ categories: Set<NotificationCategory>) async {
        let registered = await center.categories()
        if categories.isSubset(of: registered) { return }
        let replaced = Set(categories.map(\.identifier))
        await center.setCategories(registered.filter { !replaced.contains($0.identifier) }.union(categories))
    }

    /// Forgets the reminder buttons no waiting or showing reminder uses any more.
    private func pruneReminderCategories() async {
        let registered = await center.categories()
        var used = Set(await center.pendingRequests().map(\.categoryIdentifier))
        used.formUnion(await center.deliveredNotifications().map(\.request.categoryIdentifier))
        let kept = registered.filter { !$0.identifier.hasPrefix(Self.categoryReminder) || used.contains($0.identifier) }
        if kept != registered { await center.setCategories(kept) }
    }

    // MARK: - Must-do

    /// A weekly goal's must-do day (issue #165): why the apps are locked today. Tapping it opens
    /// Home, where the goal's card logs the session. Returns false when it could not be posted.
    public func mustDo(goalId: Int, title: String, body: String) async -> Bool {
        var request = Self.base(channel: Self.chReminder, id: Self.mustDoId(goalId), title: title, body: body, route: .home)
        request.threadIdentifier = Self.threadMustDo
        return await post(request)
    }

    public func clearMustDo(_ goalId: Int) async {
        await center.removeDelivered([Self.mustDoId(goalId)])
    }

    /// The goals whose must-do notification is in Notification Centre right now.
    public func mustDoShowing() async -> Set<Int> {
        Set(await center.deliveredNotifications().compactMap { Self.mustDoGoalId($0.request.identifier) })
    }

    public static func mustDoId(_ goalId: Int) -> String { "\(idMustDoBase)\(goalId)" }

    /// The goal a must-do notification's identifier names, or nil for any other notification.
    public static func mustDoGoalId(_ identifier: String) -> Int? {
        identifier.hasPrefix(idMustDoBase) ? Int(identifier.dropFirst(idMustDoBase.count)) : nil
    }

    private static let threadMustDo = "kept.must_do"

    // MARK: - Day complete, protection lost

    /// The day was finished with nothing of KEPT on screen (issue #9), so the celebration cannot be
    /// shown. This says the one thing that matters; the full-screen moment waits for the next open.
    public func dayComplete() async -> Bool {
        await post(Self.base(channel: Self.chRecap, id: Self.idDayDone, title: "All habits done", body: "Apps are open. Promise kept.", route: .home))
    }

    /// The day could not be protected: it says the streak survives (issue #2). On iPhone the one
    /// reason is `IPhoneCopy.screenTimeOffReason`.
    @discardableResult
    public func protectionLost(_ reason: String) async -> Bool {
        await post(
            Self.base(
                channel: Self.chReminder, id: Self.idProtection, title: "The lock stopped",
                body: "\(reason). Today won't count, but your streak is safe.", route: .settings
            )
        )
    }

    public func clearProtection() async {
        await center.removeDelivered([Self.idProtection])
    }

    // MARK: - The way in from Apple's shield (iPhone only)

    /// "Tap to open KEPT": what the shield's "Open KEPT" button posts, because a shield cannot
    /// open an app itself. Tapping it lands on the Locked screen. Returns false when it could not
    /// be posted.
    @discardableResult
    public func openKept() async -> Bool {
        await post(Self.openKeptRequest())
    }

    /// Takes "Tap to open KEPT" down: once KEPT is open, or the lock has lifted, it leads nowhere.
    public func clearOpenKept() async {
        await center.removeDelivered([Self.idOpenKept])
    }

    /// Silent: it answers a tap the person has just made.
    public static func openKeptRequest() -> NotificationRequest {
        NotificationRequest(
            identifier: idOpenKept,
            title: IPhoneCopy.openKeptNotificationTitle,
            body: IPhoneCopy.openKeptNotificationBody,
            userInfo: [extraRoute: NotificationRoute.locked.value],
            threadIdentifier: idOpenKept,
            sound: false
        )
    }

    // MARK: - With KEPT in front (iPhone only)

    /// How a notification that arrives while KEPT is on screen is shown. Android shows it the same
    /// way wherever the person is, by its channel: the reminder channel (high importance) peeks
    /// over the app and sounds, the recap channel (default importance) sounds and goes to the
    /// shade. iOS asks the app each time, and this is the answer.
    public static func presentation(_ request: NotificationRequest) -> NotificationPresentation {
        // KEPT is already open: there is nothing to tap through to.
        if request.identifier == idOpenKept { return [] }
        if request.userInfo[extraAlertOnce] != nil { return [.list] }
        switch request.userInfo[extraChannel] {
        case chRecap: return [.list, .sound]
        default: return [.banner, .list, .sound]
        }
    }

    /// FNV-1a over the UTF-8 bytes, in hex: the same text gives the same name in every process
    /// and every launch, which `Hasher` does not.
    static func stableHash(_ text: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return String(hash, radix: 16)
    }
}

/// The recap goes out through the same poster on iPhone; Android adapts it in its Hilt module.
extension KeptNotifications: RecapNotifier {
    public func showRecap(summary: RolloverEngine.DaySummary, unlocks: [RolloverEngine.Unlock]) async {
        await recap(summary: summary, unlocks: unlocks)
    }
}

/// What iOS may do with a notification that arrives while the app is in front.
public struct NotificationPresentation: OptionSet, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    /// Slides down over the app.
    public static let banner = NotificationPresentation(rawValue: 1 << 0)
    /// Stays in Notification Centre.
    public static let list = NotificationPresentation(rawValue: 1 << 1)
    public static let sound = NotificationPresentation(rawValue: 1 << 2)
}
