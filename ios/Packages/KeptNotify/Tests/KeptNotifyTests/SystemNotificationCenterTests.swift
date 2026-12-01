// No Kotlin test behind this one. What the real notification centre is handed, checked on the
// system's own types without the system: a request, its time on the wall clock, its buttons, and
// the way back from each. Showing and firing need a device.

import Foundation
import KeptCore
import Testing
import UserNotifications
@testable import KeptNotify

struct SystemNotificationCenterTests {
    private let rung = KeptNotifications.reminderRequest(
        kind: .beforeDue, title: "2 hours left. 5-day streak on the line.", body: "2 habits to go. Apps stay locked until then.",
        category: NotificationCategory(identifier: "kept.reminder.abc", actions: []),
        identifier: "kept.reminder.before_due.2026-11-25", fireAt: wall("2026-11-25", "19:00")
    )

    @Test func aScheduledRungAsTheSystemTakesIt() throws {
        let system = SystemNotificationCenter.systemRequest(rung)
        #expect(system.identifier == "kept.reminder.before_due.2026-11-25")
        #expect(system.content.title == "2 hours left. 5-day streak on the line.")
        #expect(system.content.body == "2 habits to go. Apps stay locked until then.")
        #expect(system.content.categoryIdentifier == "kept.reminder.abc")
        #expect(system.content.threadIdentifier == "kept.reminder")
        #expect(system.content.sound == .default)
        #expect(system.content.interruptionLevel == .active)
        #expect(NotificationRoute.parse(system.content.userInfo) == .home)
        #expect(system.content.userInfo["reminder_kind"] as? String == "before_due")

        let trigger = try #require(system.trigger as? UNCalendarNotificationTrigger)
        #expect(!trigger.repeats)
        let components = trigger.dateComponents
        #expect([components.year, components.month, components.day, components.hour, components.minute, components.second] == [2026, 11, 25, 19, 0, 0])
        // Gregorian whatever calendar the phone shows, and no zone: the wall clock of wherever
        // the phone is when the time comes.
        #expect(components.calendar?.identifier == .gregorian)
        #expect(components.timeZone == nil)
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let fires = try #require(newYork.date(from: components))
        #expect(Instant(fires) == at("2026-11-25", "19:00", zone: newYork.timeZone))
    }

    @Test func theSystemWorksOutTheSameMomentFromTheTrigger() throws {
        // A wall-clock time well ahead, read by the system in whatever zone this Mac is in.
        let fireAt = LocalDateTime.of(2031, 3, 14, 7, 0)
        let next = try #require(SystemNotificationCenter.trigger(fireAt).nextTriggerDate())
        #expect(Instant(next) == fireAt.toInstant(zone: .current))
    }

    @Test func aRequestComesBackFromTheSystemUnchanged() {
        // What `setPendingReminders` relies on to leave an unchanged rung alone.
        #expect(SystemNotificationCenter.request(SystemNotificationCenter.systemRequest(rung)) == rung)

        let redraw = KeptNotifications.reminderRequest(kind: .morning, title: "1 thing today", body: "b", category: nil, alertOnce: true, identifier: "kept.reminder", fireAt: nil)
        let system = SystemNotificationCenter.systemRequest(redraw)
        #expect(system.trigger == nil)
        #expect(system.content.sound == nil)
        #expect(system.content.interruptionLevel == .passive)
        #expect(SystemNotificationCenter.request(system) == redraw)

        let open = KeptNotifications.openKeptRequest()
        #expect(SystemNotificationCenter.request(SystemNotificationCenter.systemRequest(open)) == open)
    }

    @Test func buttonsAsTheSystemTakesThem() throws {
        let category = try #require(KeptNotifications.reminderCategory(actions: [KeptNotifications.MarkDoneAction(habitId: 3, label: "Mark done")], openApp: true))
        let system = SystemNotificationCenter.systemCategory(category)
        #expect(system.identifier == category.identifier)
        #expect(system.actions.map(\.identifier) == ["kept.action.MARK_DONE.3", "kept.action.OPEN_KEPT"])
        #expect(system.actions.map(\.title) == ["Mark done", "Open KEPT"])
        // "Mark done" runs with KEPT in the background; "Open KEPT" brings it to the front.
        #expect(system.actions.map { $0.options.contains(.foreground) } == [false, true])
        #expect(system.actions.allSatisfy { !$0.options.contains(.authenticationRequired) && !$0.options.contains(.destructive) })
        #expect(SystemNotificationCenter.category(system) == category)
    }

    @Test func thePermissionAsTheSystemReportsIt() {
        #expect(SystemNotificationCenter.authorization(.notDetermined) == .notDetermined)
        #expect(SystemNotificationCenter.authorization(.denied) == .denied)
        #expect(SystemNotificationCenter.authorization(.authorized) == .authorized)
        #expect(SystemNotificationCenter.authorization(.provisional) == .provisional)
        #expect(NotificationAuthorization.allCases.filter(\.allowsPosting) == [.authorized, .provisional, .ephemeral])
    }

    @Test func whatTheDelegateTellsTheSystemAndHearsFromIt() {
        #expect(NotificationDelegate.options([.banner, .list, .sound]) == [.banner, .list, .sound])
        #expect(NotificationDelegate.options([.list, .sound]) == [.list, .sound])
        #expect(NotificationDelegate.options([.list]) == [.list])
        #expect(NotificationDelegate.options([]) == [])

        #expect(NotificationDelegate.action(UNNotificationDefaultActionIdentifier) == .open)
        #expect(NotificationDelegate.action(UNNotificationDismissActionIdentifier) == .dismiss)
        #expect(NotificationDelegate.action("kept.action.MARK_DONE.3") == .button("kept.action.MARK_DONE.3"))
    }
}
