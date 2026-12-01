// No Kotlin test behind this one: Android's NotificationActionReceiver and ReminderPoster have no
// unit tests of their own (the decision they draw is tested in ReminderPlanTest).

import Foundation
import KeptAnalytics
import KeptCore
import KeptData
import Testing
@testable import KeptNotify

/// What the person does with a notification, and what follows. Wednesday 25 November 2026, the
/// 7:00 am to 9:00 pm window, a five-day streak; the reminder acted on is the 7:00 pm rung, which
/// arrived with KEPT closed.
struct RemindersTests {
    /// Two habits unless told otherwise, the 7:00 pm rung showing, and nothing of KEPT in front.
    private func rig(_ extra: (title: String, proof: ProofType)? = nil, failAfterTick: Bool = false) async throws -> (Rig, read: Int, run: Int, reminder: NotificationRequest) {
        let rig = try await Rig("18:00", failAfterTick: failAfterTick)
        let read = try await rig.habit("Read")
        let run = try await rig.habit("Run")
        if let extra { try await rig.habit(extra.title, proof: extra.proof) }
        await rig.scheduler.rescheduleAll()
        rig.goTo("19:05")
        return (rig, read, run, try rig.remindersShowing.single())
    }

    private func markDone(_ habitId: Int) -> String { NotificationActionReceiver.markDoneAction(habitId) }

    // MARK: - Mark done

    @Test func markDoneTicksTheHabitLiftsTheLockAndRewordsTheReminders() async throws {
        let (rig, read, run, reminder) = try await rig()
        #expect(rig.buttons(reminder) == ["Done: Read", "Done: Run"])

        let route = await rig.press(markDone(read), on: reminder)

        // Handled in the background: there is no screen to open.
        #expect(route == nil)
        #expect(try await rig.graph.habits.today().habits.filter(\.isDone).map(\.id) == [read])
        #expect(rig.dataAnalytics.properties(of: "habit_completed").map { $0["source"] } == [.string("notification")])
        // The reminder is reported as fired, then the tap; the shields are seen to once the tick
        // is stored, and before the rungs still waiting are worded again.
        #expect(rig.log.all == ["reminder_fired", "reminder_action_tapped", "lock.refresh"])
        let waitingAtRefresh = try #require(rig.lock.waitingAtRefresh.first)
        #expect(waitingAtRefresh.first?.body == "2 habits to go. Apps stay locked until then.")
        #expect(rig.analytics.named("reminder_action_tapped").map(\.properties) == [["kind": .string("before_due"), "action": .string("mark_done")]])
        let lastCall = try rig.pending(.lastCall)
        #expect(lastCall.body == "1 habit to go. Apps stay locked until then.")
        #expect(rig.buttons(lastCall) == ["Mark done"])

        // The reminder is back without the habit just ticked, under the same identifier, quietly.
        let redrawn = try rig.remindersShowing.single()
        #expect(redrawn.identifier == reminder.identifier)
        #expect(redrawn.title == "1h 55m left. 5-day streak on the line.")
        #expect(redrawn.body == "1 habit to go. Apps stay locked until then.")
        #expect(!redrawn.sound && redrawn.interruption == .passive)
        #expect(redrawn.userInfo == ["reminder_kind": "before_due", "route": "home", "channel": "kept_reminder", "alert_once": "1"])
        #expect(redrawn.fireAt == nil)
        let button = try #require(rig.center.registered.first { $0.identifier == redrawn.categoryIdentifier }).actions.single()
        #expect(button == NotificationAction(identifier: markDone(run), title: "Mark done"))
        // No day is finished yet, so nothing else is said.
        #expect(rig.showing.count == 1)
    }

    @Test func theLastHabitFromTheButtonsFinishesTheDay() async throws {
        let (rig, read, run, reminder) = try await rig()
        await rig.press(markDone(read), on: reminder)
        let redrawn = try rig.remindersShowing.single()

        let route = await rig.press(markDone(run), on: redrawn)

        #expect(route == nil)
        #expect(try await rig.graph.habits.today().allDoneOnTime)
        // The reminder is gone for good, and with nothing of KEPT on screen the day is announced.
        let announced = try rig.showing.single()
        #expect(announced.identifier == "kept.day_done")
        #expect(announced.title == "All habits done")
        #expect(announced.body == "Apps are open. Promise kept.")
        #expect(announced.userInfo == ["route": "home", "channel": "kept_recap"])
        // The full-screen moment waits for the next open.
        #expect(try await rig.graph.prefs.currentSettings().celebrationPendingDate == "2026-11-25")
        // Only tomorrow's rungs are left waiting.
        #expect(rig.waiting == ["morning 2026-11-26 07:00", "before_due 2026-11-26 19:00", "last_call 2026-11-26 20:30"])
        #expect(rig.log.all.suffix(2) == ["reminder_action_tapped", "lock.refresh"])
    }

    @Test func withKeptInFrontTheDayIsNotAnnounced() async throws {
        let (rig, read, run, reminder) = try await rig()
        _ = try await rig.graph.actions.complete(habitId: read)
        // Notification Centre pulled down over the app.
        rig.foreground.set(true)
        await rig.press(markDone(run), on: reminder)
        #expect(rig.showing.isEmpty)
        #expect(try await rig.graph.habits.today().allDoneOnTime)
    }

    @Test func aButtonTappedTwiceTicksOnce() async throws {
        let (rig, read, _, reminder) = try await rig()
        await rig.press(markDone(read), on: reminder)
        await rig.press(markDone(read), on: reminder)

        #expect(rig.dataAnalytics.properties(of: "habit_completed").count == 1)
        #expect(try await rig.graph.habits.today().done == 1)
        #expect(try await rig.graph.prefs.currentSprig().level == 3)
        // Still one reminder, still one button.
        #expect(rig.buttons(try rig.remindersShowing.single()) == ["Mark done"])
    }

    @Test func aHabitThatHasBecomeAPhotoHabitIsNotTickedFromAnOldButton() async throws {
        let (rig, read, _, reminder) = try await rig()
        // Edited to need a photo while the reminder with its "Done: Read" button was showing.
        var habit = try #require(try await rig.graph.database.habitDao().byId(read))
        habit.proofType = .photo
        try await rig.graph.habits.updateHabit(habit)

        let route = await rig.press(markDone(read), on: reminder)

        #expect(route == nil)
        #expect(try await rig.graph.habits.today().done == 0)
        #expect(rig.analytics.named("reminder_action_tapped").isEmpty)
        #expect(!rig.log.all.contains("lock.refresh"))
        // Redrawn as it now stands: the photo habit sends the person into KEPT.
        let redrawn = try rig.remindersShowing.single()
        #expect(rig.buttons(redrawn) == ["Done: Run", "Open KEPT"])
        #expect(redrawn.userInfo["alert_once"] == "1")
    }

    @Test func aButtonThatNamesNoHabitDoesNothing() async throws {
        let (rig, _, _, reminder) = try await rig()
        for button in ["kept.action.MARK_DONE.0", "kept.action.MARK_DONE.-4", "kept.action.MARK_DONE.x", "kept.action.MARK_DONE", "something.else"] {
            let route = await rig.receiver.onReceive(NotificationResponse(action: .button(button), request: reminder))
            #expect(route == nil)
        }
        #expect(rig.log.all == ["reminder_fired"])
        #expect(try await rig.graph.habits.today().done == 0)
        #expect(rig.remindersShowing == [reminder])
    }

    @Test func aButtonForAHabitRemovedSinceLeavesTheReminderTrue() async throws {
        let (rig, read, _, reminder) = try await rig()
        try await rig.graph.habits.removeHabit(read)
        await rig.press(markDone(read), on: reminder)
        #expect(try await rig.graph.habits.today().done == 0)
        // The lock and the reminders are still brought in line, and the reminder is redrawn
        // without the habit that is gone.
        #expect(rig.log.all.last == "lock.refresh")
        let redrawn = try rig.remindersShowing.single()
        #expect(redrawn.body == "1 habit to go. Apps stay locked until then.")
        #expect(rig.buttons(redrawn) == ["Mark done"])
    }

    @Test func aFailureAfterTheTickStillLiftsTheLock() async throws {
        let (rig, read, run, reminder) = try await rig(failAfterTick: true)
        await rig.press(markDone(read), on: reminder)
        let redrawn = try rig.remindersShowing.single()
        // This tick finishes the day; the seam that follows it throws.
        await rig.press(markDone(run), on: redrawn)

        #expect(try await rig.graph.habits.today().allDone)
        #expect(rig.log.all.suffix(2) == ["reminder_action_tapped", "lock.refresh"])
        #expect(rig.lock.waitingAtRefresh.count == 2)
        #expect(rig.remindersShowing.isEmpty)
        #expect(rig.waiting == ["morning 2026-11-26 07:00", "before_due 2026-11-26 19:00", "last_call 2026-11-26 20:30"])
    }

    @Test func aReminderWithNoKindIsReportedAsBeforeDue() async throws {
        let (rig, read, _, reminder) = try await rig()
        var old = reminder
        old.userInfo["reminder_kind"] = "noon"
        await rig.press(markDone(read), on: old)
        #expect(rig.analytics.named("reminder_action_tapped").map(\.properties) == [["kind": .string("before_due"), "action": .string("mark_done")]])
        #expect(try rig.remindersShowing.single().userInfo["reminder_kind"] == "before_due")
    }

    @Test func theMorningRungIsRedrawnAsTheMorningRung() async throws {
        let rig = try await Rig("06:00")
        let read = try await rig.habit("Read")
        try await rig.habit("Run")
        await rig.scheduler.rescheduleAll()
        rig.goTo("07:10")
        let morning = try rig.remindersShowing.single()

        await rig.press(markDone(read), on: morning)

        let redrawn = try rig.remindersShowing.single()
        #expect(redrawn.identifier == "kept.reminder.morning.2026-11-25")
        #expect(redrawn.title == "1 thing today")
        #expect(redrawn.body == "Apps lock until they're done. You have until 9:00 pm.")
        #expect(rig.analytics.named("reminder_action_tapped").map(\.properties) == [["kind": .string("morning"), "action": .string("mark_done")]])
    }

    /// As on Android: a "Mark done" tap after the give-up time is redrawn against the next give-up
    /// time ahead, tomorrow's. Carried over as it is.
    @Test func afterTheGiveUpTimeTheRedrawCountsToTomorrows() async throws {
        let (rig, read, _, reminder) = try await rig()
        rig.goTo("21:30")
        await rig.press(markDone(read), on: reminder)
        let redrawn = try rig.remindersShowing.single()
        #expect(redrawn.title == "23h 30m left. 5-day streak on the line.")
        #expect(redrawn.body == "1 habit to go. Apps stay locked until then.")
    }

    // MARK: - Open KEPT, a plain tap, a dismissal

    @Test func openKeptOpensHomeAndIsReported() async throws {
        let (rig, _, _, reminder) = try await rig(("Gym", .photo))
        #expect(rig.buttons(reminder) == ["Done: Read", "Done: Run", "Open KEPT"])

        let route = await rig.press(NotificationActionReceiver.actionOpenKept, on: reminder)

        #expect(route == .home)
        #expect(rig.analytics.named("reminder_action_tapped").map(\.properties) == [["kind": .string("before_due"), "action": .string("open_app")]])
        #expect(try await rig.graph.habits.today().done == 0)
        #expect(!rig.log.all.contains("lock.refresh"))
    }

    @Test func openKeptOnAReminderThatNamesNoRungIsNotReported() async throws {
        let (rig, _, _, reminder) = try await rig(("Gym", .photo))
        var bare = reminder
        bare.userInfo["reminder_kind"] = nil
        #expect(await rig.press(NotificationActionReceiver.actionOpenKept, on: bare) == .home)
        #expect(rig.analytics.named("reminder_action_tapped").isEmpty)
    }

    @Test func aPlainTapOpensTheScreenTheNotificationNames() async throws {
        let (rig, _, _, reminder) = try await rig()
        func tap(_ request: NotificationRequest) async -> NotificationRoute? {
            await rig.receiver.onReceive(NotificationResponse(action: .open, request: request))
        }
        #expect(await tap(reminder) == .home)
        // A tap on the body of a reminder is not a button: nothing is reported, nothing ticked.
        #expect(rig.analytics.named("reminder_action_tapped").isEmpty)
        #expect(try await rig.graph.habits.today().done == 0)

        let summary = RolloverEngine.DaySummary(
            date: LocalDate.of(2026, 11, 24), habitsDone: 2, habitsTotal: 2, lockedMillis: 0, breaksUsed: 0, unprotected: false,
            hollow: false, broken: false, writtenOff: false, countedForStreak: true, shieldConsumed: false, streakReset: false,
            levelEnd: 4, formEnd: .sprig, streakEnd: 6
        )
        #expect(await tap(KeptNotifications.recapRequest(summary: summary, unlocks: [])) == .recap)
        #expect(await tap(KeptNotifications.openKeptRequest()) == .locked)

        await rig.notifications.protectionLost(IPhoneCopy.screenTimeOffReason)
        _ = await rig.notifications.mustDo(goalId: 1, title: "No exercise yet this week", body: "…")
        _ = await rig.notifications.dayComplete()
        let byId = Dictionary(uniqueKeysWithValues: rig.showing.map { ($0.identifier, $0) })
        #expect(await tap(try #require(byId["kept.protection"])) == .settings)
        #expect(await tap(try #require(byId["kept.must_do.1"])) == .home)
        #expect(await tap(try #require(byId["kept.day_done"])) == .home)

        // One that names no screen KEPT knows opens Home.
        #expect(await tap(NotificationRequest(identifier: "x", title: "", body: "", userInfo: ["route": "nowhere"])) == .home)
        #expect(await tap(NotificationRequest(identifier: "x", title: "", body: "")) == .home)
    }

    @Test func aDismissalAsksForNothing() async throws {
        let (rig, _, _, reminder) = try await rig()
        #expect(await rig.receiver.onReceive(NotificationResponse(action: .dismiss, request: reminder)) == nil)
        #expect(rig.log.all == ["reminder_fired"])
    }

    // MARK: - A rung arriving with KEPT in front

    @Test func aRungThatArrivesOverTheAppTakesThePlaceOfTheLastAndIsReported() async throws {
        let rig = try await Rig("06:00")
        try await rig.habit("Read")
        await rig.scheduler.rescheduleAll()
        rig.goTo("07:30")
        rig.goTo("19:00")
        #expect(rig.remindersShowing.count == 2)
        #expect(rig.analytics.events.isEmpty)

        await rig.receiver.onReminderShown("kept.reminder.before_due.2026-11-25")

        #expect(rig.remindersShowing.map(\.identifier) == ["kept.reminder.before_due.2026-11-25"])
        #expect(rig.analytics.named("reminder_fired").map(\.properties) == [["kind": .string("morning")], ["kind": .string("before_due")]])
        // Nothing that waits is touched, and the next run reports nothing twice.
        #expect(rig.waiting.first == "last_call 2026-11-25 20:30")
        #expect(rig.center.pending.count == 4)
        await rig.scheduler.rescheduleAll()
        #expect(rig.analytics.events.count == 2)
        #expect(rig.center.pending.count == 4)
    }

    // MARK: - The poster

    @Test func aReminderPostedNowTakesThePlaceOfTheOneShowing() async throws {
        let (rig, _, _, reminder) = try await rig()
        #expect(try await rig.poster.post(kind: .lastCall))
        let posted = try rig.remindersShowing.single()
        #expect(posted.identifier == "kept.reminder")
        #expect(posted.identifier != reminder.identifier)
        #expect(posted.title == "1h 55m left. 5-day streak on the line.")
        #expect(posted.sound && posted.interruption == .active)
        #expect(posted.userInfo["alert_once"] == nil)
        #expect(posted.userInfo["reminder_kind"] == "last_call")
    }

    @Test func thePosterSkipsAndClearsAsTheDecisionSays() async throws {
        let (rig, read, run, _) = try await rig()
        try await rig.settings { $0.remindersEnabled = false }
        #expect(try await !rig.poster.post(kind: .beforeDue))
        #expect(rig.remindersShowing.isEmpty)

        try await rig.settings { $0.remindersEnabled = true }
        #expect(try await rig.poster.post(kind: .beforeDue))
        _ = try await rig.graph.habits.markDone(habitId: read)
        _ = try await rig.graph.habits.markDone(habitId: run)
        #expect(rig.remindersShowing.count == 1)
        #expect(try await !rig.poster.post(kind: .beforeDue))
        #expect(rig.remindersShowing.isEmpty)

        // Before onboarding nothing is posted and nothing is taken down.
        _ = await rig.notifications.reminder(kind: .morning, title: "t", body: "b")
        try await rig.settings { $0.onboardingDone = false }
        #expect(try await !rig.poster.post(kind: .beforeDue))
        #expect(rig.remindersShowing.count == 1)
        await rig.poster.clear()
        #expect(rig.remindersShowing.isEmpty)
    }

    @Test func withNotificationsNotAllowedThePosterPostsNothing() async throws {
        let (rig, _, _, reminder) = try await rig()
        rig.center.authorization = .denied
        #expect(try await !rig.poster.post(kind: .beforeDue))
        // And what is showing is not disturbed.
        #expect(rig.remindersShowing == [reminder])
    }

    // MARK: - Identifiers

    @Test func aButtonNamesItsHabit() {
        #expect(NotificationActionReceiver.markDoneAction(12) == "kept.action.MARK_DONE.12")
        #expect(NotificationActionReceiver.habitId(action: "kept.action.MARK_DONE.12") == 12)
        #expect(NotificationActionReceiver.habitId(action: "kept.action.MARK_DONE.") == nil)
        #expect(NotificationActionReceiver.habitId(action: "kept.action.OPEN_KEPT") == nil)
        #expect(NotificationActionReceiver.habitId(action: "kept.action.MARK_DONE_12") == nil)
    }
}
