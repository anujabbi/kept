// No Kotlin test behind this one: KeptNotifications.kt is exercised on Android through
// MustDoNotifierTest and by hand. These cover what the iPhone keeps of it: the recap's title
// priority, the words and route of each notification, and one replacing another of its kind.

import Foundation
import KeptCore
import KeptData
import Testing
@testable import KeptNotify

struct KeptNotificationsTests {
    private let center = RecordingNotificationCenter()
    private var notifications: KeptNotifications { KeptNotifications(center: center) }

    private func summary(
        done: Int = 2,
        total: Int = 3,
        streak: Int = 7,
        hollow: Bool = false,
        counted: Bool = false,
        shield: Bool = false,
        reset: Bool = false
    ) -> RolloverEngine.DaySummary {
        RolloverEngine.DaySummary(
            date: LocalDate.of(2026, 11, 24), habitsDone: done, habitsTotal: total, lockedMillis: 0, breaksUsed: 0,
            unprotected: hollow, hollow: hollow, broken: false, writtenOff: false, countedForStreak: counted,
            shieldConsumed: shield, streakReset: reset, levelEnd: 4, formEnd: .bud, streakEnd: streak
        )
    }

    private func unlock(_ form: SprigForm) -> RolloverEngine.Unlock {
        RolloverEngine.Unlock(form: form, date: LocalDate.of(2026, 11, 24), streakAtUnlock: 7)
    }

    private func title(_ summary: RolloverEngine.DaySummary, _ unlocks: [RolloverEngine.Unlock] = []) -> String {
        KeptNotifications.recapRequest(summary: summary, unlocks: unlocks).title
    }

    // MARK: - Recap

    @Test func theRecapTitleInItsOrderOfPriority() {
        // Each line has everything below it true as well, so only the order decides.
        #expect(title(summary(hollow: true, counted: true, shield: true, reset: true), [unlock(.bud), unlock(.bloom)]) == "Sprig evolved into Bloom")
        #expect(title(summary(hollow: true, counted: true, shield: true, reset: true)) == "The lock was off. Streak held at 7")
        #expect(title(summary(counted: true, shield: true, reset: true)) == "Yesterday's promise was kept")
        #expect(title(summary(shield: true, reset: true)) == "Shield used. Streak held at 7")
        #expect(title(summary(reset: true)) == "Streak reset. Today is a fresh start")
        #expect(title(summary()) == "Yesterday, wrapped up")
    }

    @Test func eachRecapTitleAlone() {
        #expect(title(summary(), [unlock(.celestial)]) == "Sprig evolved into Celestial")
        #expect(title(summary(streak: 12, hollow: true)) == "The lock was off. Streak held at 12")
        #expect(title(summary(counted: true)) == "Yesterday's promise was kept")
        #expect(title(summary(streak: 3, shield: true)) == "Shield used. Streak held at 3")
        #expect(title(summary(streak: 0, reset: true)) == "Streak reset. Today is a fresh start")
    }

    @Test func theRecapBodyCountsHabitsAndTheStreak() {
        let request = KeptNotifications.recapRequest(summary: summary(done: 2, total: 3, streak: 7), unlocks: [])
        #expect(request.body == "2 of 3 habits \u{00B7} 7 day streak")
        #expect(request.identifier == "kept.recap")
        #expect(request.userInfo == ["route": "recap", "channel": "kept_recap"])
        #expect(request.fireAt == nil && request.sound && request.interruption == .active)
        #expect(request.categoryIdentifier.isEmpty)
    }

    @Test func aNewRecapTakesThePlaceOfTheLast() async throws {
        await notifications.recap(summary: summary(counted: true), unlocks: [])
        await notifications.showRecap(summary: summary(reset: true), unlocks: [])
        #expect(try center.delivered.single().request.title == "Streak reset. Today is a fresh start")
    }

    @Test func theRolloverHandsItsRecapToTheNotifications() async throws {
        // A day with one habit, left undone, and KEPT opened the next morning.
        let rig = try await Rig("09:00", streak: 0)
        try await rig.settings { $0.firstUseDate = LocalDate.of(2026, 11, 25) }
        try await rig.habit("Read")
        try await rig.graph.habits.syncCounts(date: "2026-11-25")
        rig.goTo("2026-11-26", "08:00")
        #expect(try await rig.graph.rollover.runPending().count == 1)
        let recap = try rig.showing.single()
        #expect(recap.identifier == "kept.recap")
        #expect(recap.body == "0 of 1 habits \u{00B7} 0 day streak")
        #expect(recap.userInfo["route"] == "recap")
    }

    // MARK: - The others

    @Test func dayCompleteProtectionLostAndTheWayInFromTheShield() async throws {
        #expect(await notifications.dayComplete())
        #expect(await notifications.protectionLost(IPhoneCopy.screenTimeOffReason))
        #expect(await notifications.openKept())
        let shown = Dictionary(uniqueKeysWithValues: center.delivered.map { ($0.request.identifier, $0.request) })
        #expect(shown.count == 3)

        let done = try #require(shown["kept.day_done"])
        #expect(done.title == "All habits done")
        #expect(done.body == "Apps are open. Promise kept.")
        #expect(done.userInfo == ["route": "home", "channel": "kept_recap"])

        let lost = try #require(shown["kept.protection"])
        #expect(lost.title == "The lock stopped")
        #expect(lost.body == "Screen Time access was off. Today won't count, but your streak is safe.")
        #expect(lost.userInfo == ["route": "settings", "channel": "kept_reminder"])

        let open = try #require(shown["kept.open_kept"])
        #expect(open.title == "Tap to open KEPT")
        #expect(open.body == "Tick off today's habits to unlock your apps.")
        #expect(open.userInfo == [NotificationRoute.userInfoKey: NotificationRoute.locked.value])
        #expect(!open.sound && open.interruption == .active && open.fireAt == nil)
        #expect(open == KeptNotifications.openKeptRequest())

        // Protection is back: its notice comes down, the others stay.
        await notifications.clearProtection()
        #expect(Set(center.delivered.map(\.request.identifier)) == ["kept.day_done", "kept.open_kept"])
        // Asked for again from the shield, it is one notification, not two.
        await notifications.openKept()
        #expect(center.delivered.count == 2)
        // KEPT is opened another way: it leads nowhere now.
        await notifications.clearOpenKept()
        #expect(center.delivered.map(\.request.identifier) == ["kept.day_done"])
    }

    @Test func oneMustDoNotificationPerGoal() async throws {
        #expect(await notifications.mustDo(goalId: 4, title: "No exercise yet this week", body: "a"))
        #expect(await notifications.mustDo(goalId: 11, title: "3 of 7 practice so far this week", body: "b"))
        #expect(await notifications.mustDo(goalId: 4, title: "1 of 4 exercise so far this week", body: "c"))
        #expect(await notifications.mustDoShowing() == [4, 11])
        let first = try center.delivered.map(\.request).filter { $0.identifier == "kept.must_do.4" }.single()
        #expect(first.title == "1 of 4 exercise so far this week")
        #expect(first.userInfo == ["route": "home", "channel": "kept_reminder"])
        // They stack together, apart from the reminders.
        #expect(Set(center.delivered.map(\.request.threadIdentifier)) == ["kept.must_do"])

        await notifications.clearMustDo(4)
        #expect(await notifications.mustDoShowing() == [11])
        // Other notifications are not must-do ones.
        _ = await notifications.dayComplete()
        _ = await notifications.reminder(kind: .morning, title: "t", body: "b")
        #expect(await notifications.mustDoShowing() == [11])

        #expect(KeptNotifications.mustDoId(12) == "kept.must_do.12")
        #expect(KeptNotifications.mustDoGoalId("kept.must_do.12") == 12)
        #expect(KeptNotifications.mustDoGoalId("kept.must_do.") == nil)
        #expect(KeptNotifications.mustDoGoalId("kept.reminder.morning.2026-11-25") == nil)
    }

    @Test func nothingIsPostedWhileNotificationsAreNotAllowed() async {
        for status in [NotificationAuthorization.denied, .notDetermined] {
            center.authorization = status
            #expect(await !notifications.canPost())
            #expect(await !notifications.dayComplete())
            #expect(await !notifications.protectionLost("x"))
            #expect(await !notifications.openKept())
            #expect(await !notifications.mustDo(goalId: 1, title: "t", body: "b"))
            #expect(await !notifications.reminder(kind: .morning, title: "t", body: "b"))
            await notifications.recap(summary: summary(), unlocks: [])
        }
        #expect(center.added.isEmpty && center.delivered.isEmpty && center.registered.isEmpty)
        #expect(center.timesAsked == 0)

        for status in [NotificationAuthorization.authorized, .provisional, .ephemeral] {
            center.authorization = status
            #expect(await notifications.canPost())
        }
    }

    @Test func aRefusalByTheSystemIsNotPosted() async {
        center.failing = true
        #expect(await !notifications.dayComplete())
        #expect(await !notifications.mustDo(goalId: 1, title: "t", body: "b"))
        #expect(center.delivered.isEmpty)
    }

    @Test func askingForPermission() async {
        center.authorization = .notDetermined
        center.grantsWhenAsked = false
        #expect(await !notifications.requestPermission())
        #expect(center.authorization == .denied)
        // The system asks once; after a no it does not ask again.
        center.grantsWhenAsked = true
        #expect(await !notifications.requestPermission())
        #expect(center.timesAsked == 1)

        center.authorization = .notDetermined
        #expect(await notifications.requestPermission())
        #expect(await notifications.canPost())
    }

    // MARK: - Reminders

    @Test func aReminderShownNowCarriesItsButtonsAndReplacesTheLast() async throws {
        let actions = [KeptNotifications.MarkDoneAction(habitId: 3, label: "Done: Read"), KeptNotifications.MarkDoneAction(habitId: 5, label: "Done: Run")]
        #expect(await notifications.reminder(kind: .beforeDue, title: "2 hours left. Sprig is waiting.", body: "3 habits to go.", actions: actions, openApp: true))
        let first = try center.delivered.single().request
        #expect(first.identifier == "kept.reminder")
        #expect(first.threadIdentifier == "kept.reminder")
        #expect(first.userInfo == ["reminder_kind": "before_due", "route": "home", "channel": "kept_reminder"])
        let category = try center.registered.single()
        #expect(category.identifier == first.categoryIdentifier)
        #expect(category.identifier.hasPrefix("kept.reminder."))
        #expect(category.actions == [
            NotificationAction(identifier: "kept.action.MARK_DONE.3", title: "Done: Read"),
            NotificationAction(identifier: "kept.action.MARK_DONE.5", title: "Done: Run"),
            NotificationAction(identifier: "kept.action.OPEN_KEPT", title: "Open KEPT", foreground: true),
        ])

        // A rung that arrived under its own identifier is replaced too, as Android's one id does.
        #expect(await notifications.reminder(kind: .lastCall, title: "30 minutes left.", body: "b", identifier: "kept.reminder.last_call.2026-11-25"))
        let second = try center.delivered.single().request
        #expect(second.identifier == "kept.reminder.last_call.2026-11-25")
        // No buttons: no category.
        #expect(second.categoryIdentifier.isEmpty)

        await notifications.clearReminder()
        #expect(center.delivered.isEmpty)
    }

    @Test func theSameButtonsAlwaysGiveTheSameCategory() throws {
        let read = KeptNotifications.MarkDoneAction(habitId: 3, label: "Done: Read")
        let run = KeptNotifications.MarkDoneAction(habitId: 5, label: "Done: Run")
        let a = try #require(KeptNotifications.reminderCategory(actions: [read, run], openApp: false))
        #expect(a == KeptNotifications.reminderCategory(actions: [read, run], openApp: false))
        // Any difference in the buttons is a different category: order, a title, a habit, the way in.
        let others = [
            KeptNotifications.reminderCategory(actions: [run, read], openApp: false),
            KeptNotifications.reminderCategory(actions: [read, run], openApp: true),
            KeptNotifications.reminderCategory(actions: [read], openApp: false),
            KeptNotifications.reminderCategory(actions: [read, KeptNotifications.MarkDoneAction(habitId: 5, label: "Done: Row")], openApp: false),
            KeptNotifications.reminderCategory(actions: [read, KeptNotifications.MarkDoneAction(habitId: 6, label: "Done: Run")], openApp: false),
            KeptNotifications.reminderCategory(actions: [], openApp: true),
        ]
        #expect(Set(others.compactMap { $0?.identifier } + [a.identifier]).count == 7)
        #expect(KeptNotifications.reminderCategory(actions: [], openApp: false) == nil)
        // The name does not change between launches (a hash seeded per process would).
        #expect(KeptNotifications.stableHash("") == "cbf29ce484222325")
        #expect(KeptNotifications.stableHash("a") == "af63dc4c8601ec8c")
    }

    @Test func whichNotificationsAreReminders() {
        #expect(KeptNotifications.reminderId(kind: .beforeDue, date: LocalDate.of(2026, 11, 25)) == "kept.reminder.before_due.2026-11-25")
        #expect(KeptNotifications.isReminder("kept.reminder"))
        #expect(KeptNotifications.isReminder("kept.reminder.morning.2026-11-25"))
        for other in ["kept.recap", "kept.must_do.4", "kept.day_done", "kept.protection", "kept.open_kept", "kept.reminders"] {
            #expect(!KeptNotifications.isReminder(other))
        }
    }

    // MARK: - With KEPT in front

    @Test func howEachKindIsShownOverTheApp() async throws {
        let reminder = KeptNotifications.reminderRequest(kind: .morning, title: "t", body: "b", category: nil, identifier: "kept.reminder.morning.2026-11-25", fireAt: wall("2026-11-25", "07:00"))
        #expect(KeptNotifications.presentation(reminder) == [.banner, .list, .sound])
        // A redraw after a button: it is there, and that is all.
        let redraw = KeptNotifications.reminderRequest(kind: .morning, title: "t", body: "b", category: nil, alertOnce: true, identifier: "kept.reminder", fireAt: nil)
        #expect(KeptNotifications.presentation(redraw) == [.list])

        #expect(KeptNotifications.presentation(KeptNotifications.recapRequest(summary: summary(), unlocks: [])) == [.list, .sound])
        // KEPT is already open: "Tap to open KEPT" has nothing to say.
        #expect(KeptNotifications.presentation(KeptNotifications.openKeptRequest()) == [])

        _ = await notifications.mustDo(goalId: 1, title: "t", body: "b")
        _ = await notifications.protectionLost("x")
        _ = await notifications.dayComplete()
        let shown = Dictionary(uniqueKeysWithValues: center.delivered.map { ($0.request.identifier, $0.request) })
        #expect(KeptNotifications.presentation(try #require(shown["kept.must_do.1"])) == [.banner, .list, .sound])
        #expect(KeptNotifications.presentation(try #require(shown["kept.protection"])) == [.banner, .list, .sound])
        #expect(KeptNotifications.presentation(try #require(shown["kept.day_done"])) == [.list, .sound])
    }
}
