// No Kotlin test behind this one: Android's alarms are armed against AlarmManager and worded when
// they fire, which its unit tests do not cover. On iPhone the rungs are worded ahead, so what is
// waiting with the system after each kind of change is the thing to test.

import Foundation
import KeptAnalytics
import KeptCore
import KeptData
import Testing
@testable import KeptNotify

/// What `ReminderScheduler.rescheduleAll` leaves waiting with the system. Wednesday 25 November
/// 2026, the 7:00 am to 9:00 pm window, two habits ("Read" and "Run") and a five-day streak, unless
/// a test says otherwise: the rungs are 7:00 am, 7:00 pm and 8:30 pm.
struct WorkersTests {
    private func rig(_ hhmm: String, zone: TimeZone = .gmt, onboarded: Bool = true, mustDoRidesAlong: Bool = false) async throws -> (Rig, read: Int, run: Int) {
        let rig = try await Rig(hhmm, zone: zone, onboarded: onboarded, mustDoRidesAlong: mustDoRidesAlong)
        let read = try await rig.habit("Read")
        let run = try await rig.habit("Run")
        return (rig, read, run)
    }

    private let morningBody = "Apps lock until they're done. You have until 9:00 pm."

    // MARK: - What waits

    @Test func beforeTheLockStartsTheWholeLadderWaitsWithTomorrowsBehindIt() async throws {
        let (rig, read, run) = try await rig("06:00")
        await rig.scheduler.rescheduleAll()

        #expect(rig.waiting == [
            "morning 2026-11-25 07:00", "before_due 2026-11-25 19:00", "last_call 2026-11-25 20:30",
            "morning 2026-11-26 07:00", "before_due 2026-11-26 19:00", "last_call 2026-11-26 20:30",
        ])
        let morning = try rig.pending(.morning)
        #expect(morning.title == "2 things today")
        #expect(morning.body == morningBody)
        #expect(morning.fireAt == wall("2026-11-25", "07:00"))
        let beforeDue = try rig.pending(.beforeDue)
        #expect(beforeDue.title == "2 hours left. 5-day streak on the line.")
        #expect(beforeDue.body == "2 habits to go. Apps stay locked until then.")
        #expect(try rig.pending(.lastCall).title == "30 minutes left. 5-day streak on the line.")

        // Each says which rung it is, where a tap lands and how it arrives, and they stack together.
        for (kind, request) in [("morning", morning), ("before_due", beforeDue)] {
            #expect(request.userInfo == ["reminder_kind": kind, "route": "home", "channel": "kept_reminder"])
            #expect(request.threadIdentifier == "kept.reminder")
            #expect(request.sound && request.interruption == .active)
        }
        // Two habits: each has its own button, named.
        let category = try #require(rig.center.registered.first { $0.identifier == morning.categoryIdentifier })
        #expect(category.actions == [
            NotificationAction(identifier: "kept.action.MARK_DONE.\(read)", title: "Done: Read"),
            NotificationAction(identifier: "kept.action.MARK_DONE.\(run)", title: "Done: Run"),
        ])
        #expect(Set(rig.center.pending.map(\.categoryIdentifier)) == [category.identifier])
    }

    @Test func tomorrowsRungsCountEveryHabitAndNameNoStreak() async throws {
        let (rig, read, _) = try await rig("08:00")
        _ = try await rig.graph.actions.complete(habitId: read)
        await rig.scheduler.rescheduleAll()

        // Today one habit is left; tomorrow both are, and the streak it will find is not known.
        #expect(try rig.pending(.beforeDue).body == "1 habit to go. Apps stay locked until then.")
        let morning = try rig.pending(.morning, "2026-11-26")
        #expect(morning.title == "2 things today")
        #expect(morning.body == morningBody)
        #expect(rig.buttons(morning) == ["Done: Read", "Done: Run"])
        let beforeDue = try rig.pending(.beforeDue, "2026-11-26")
        #expect(beforeDue.title == "2 hours left. Sprig is waiting.")
        #expect(beforeDue.body == "2 habits to go. Apps stay locked until then.")
        #expect(try rig.pending(.lastCall, "2026-11-26").title == "30 minutes left. Sprig is waiting.")
    }

    @Test func aRungWhoseTimeHasPassedIsNotScheduledAgain() async throws {
        let (rig, _, _) = try await rig("07:00")
        await rig.scheduler.rescheduleAll()
        // At the stroke of the lock start the morning rung is not "still ahead".
        #expect(rig.waiting.prefix(2) == ["before_due 2026-11-25 19:00", "last_call 2026-11-25 20:30"])

        rig.goTo("19:01")
        await rig.scheduler.rescheduleAll()
        #expect(rig.waiting.first == "last_call 2026-11-25 20:30")
        #expect(rig.waiting.count == 4)
    }

    // MARK: - After each kind of change

    @Test func aTickAndAnUndoRewordTheRungsStillAhead() async throws {
        let (rig, read, _) = try await rig("08:00")
        await rig.scheduler.rescheduleAll()
        #expect(try rig.pending(.beforeDue).body == "2 habits to go. Apps stay locked until then.")
        #expect(rig.buttons(try rig.pending(.beforeDue)) == ["Done: Read", "Done: Run"])

        _ = try await rig.graph.actions.complete(habitId: read)
        await rig.scheduler.rescheduleAll()
        #expect(rig.waiting.prefix(2) == ["before_due 2026-11-25 19:00", "last_call 2026-11-25 20:30"])
        #expect(try rig.pending(.beforeDue).title == "2 hours left. 5-day streak on the line.")
        #expect(try rig.pending(.beforeDue).body == "1 habit to go. Apps stay locked until then.")
        // One habit needs no name on its button.
        #expect(rig.buttons(try rig.pending(.beforeDue)) == ["Mark done"])
        #expect(rig.buttons(try rig.pending(.lastCall)) == ["Mark done"])

        _ = try await rig.graph.actions.undo(read)
        await rig.scheduler.rescheduleAll()
        #expect(try rig.pending(.lastCall).body == "2 habits to go. Apps stay locked until then.")
        #expect(rig.buttons(try rig.pending(.lastCall)) == ["Done: Read", "Done: Run"])
    }

    @Test func withTheDayDoneOnlyTomorrowsRungsWait() async throws {
        let (rig, read, run) = try await rig("08:00")
        await rig.scheduler.rescheduleAll()
        _ = try await rig.graph.actions.complete(habitId: read)
        _ = try await rig.graph.actions.complete(habitId: run)
        await rig.scheduler.rescheduleAll()

        #expect(rig.waiting == ["morning 2026-11-26 07:00", "before_due 2026-11-26 19:00", "last_call 2026-11-26 20:30"])
        #expect(try rig.pending(.morning, "2026-11-26").title == "2 things today")
    }

    @Test func acrossTheGiveUpTime() async throws {
        let (rig, _, _) = try await rig("20:29")
        await rig.scheduler.rescheduleAll()
        #expect(rig.waiting.first == "last_call 2026-11-25 20:30")

        // The last rung fires, and the give-up time passes with a habit still undone.
        rig.goTo("21:00")
        await rig.scheduler.rescheduleAll()
        #expect(rig.waiting == ["morning 2026-11-26 07:00", "before_due 2026-11-26 19:00", "last_call 2026-11-26 20:30"])
        // As on Android, the reminder that was showing stays until the next one takes its place.
        #expect(rig.remindersShowing.map(\.identifier) == ["kept.reminder.last_call.2026-11-25"])

        rig.goTo("23:30")
        await rig.scheduler.rescheduleAll()
        #expect(rig.waiting == ["morning 2026-11-26 07:00", "before_due 2026-11-26 19:00", "last_call 2026-11-26 20:30"])
    }

    @Test func withRemindersOffNothingWaitsAndTheOneShowingComesDown() async throws {
        let (rig, _, _) = try await rig("06:00")
        await rig.scheduler.rescheduleAll()
        rig.goTo("07:30")
        #expect(rig.remindersShowing.count == 1)

        try await rig.settings { $0.remindersEnabled = false }
        await rig.scheduler.rescheduleAll()
        #expect(rig.center.pending.isEmpty)
        #expect(rig.remindersShowing.isEmpty)
        #expect(rig.center.registered.isEmpty)

        // Back on: the rungs still ahead return.
        try await rig.settings { $0.remindersEnabled = true }
        await rig.scheduler.rescheduleAll()
        #expect(rig.waiting.prefix(2) == ["before_due 2026-11-25 19:00", "last_call 2026-11-25 20:30"])
    }

    @Test func clearTakesDownTheRemindersAndNothingElse() async throws {
        let (rig, _, _) = try await rig("06:00")
        await rig.scheduler.rescheduleAll()
        rig.goTo("07:30")
        _ = await rig.notifications.dayComplete()
        _ = await rig.notifications.mustDo(goalId: 3, title: "No exercise yet this week", body: "…")
        #expect(rig.showing.count == 3)

        await rig.scheduler.clear()
        #expect(rig.center.pending.isEmpty)
        #expect(Set(rig.showing.map(\.identifier)) == ["kept.day_done", "kept.must_do.3"])
    }

    @Test func beforeOnboardingIsDoneNothingWaits() async throws {
        let (rig, _, _) = try await rig("06:00", onboarded: false)
        await rig.scheduler.rescheduleAll()
        #expect(rig.center.pending.isEmpty)
        #expect(rig.center.added.isEmpty)
    }

    @Test func withNoHabitsNothingWaits() async throws {
        let (rig, read, run) = try await rig("06:00")
        await rig.scheduler.rescheduleAll()
        rig.goTo("07:30")
        #expect(rig.center.pending.count == 5 && rig.remindersShowing.count == 1)

        try await rig.graph.habits.removeHabit(read)
        try await rig.graph.habits.removeHabit(run)
        await rig.scheduler.rescheduleAll()
        #expect(rig.center.pending.isEmpty)
        #expect(rig.remindersShowing.isEmpty, "a reminder about habits that are gone stayed up")
    }

    @Test func movingTheWindowMovesTheRungs() async throws {
        let (rig, _, _) = try await rig("08:00")
        await rig.scheduler.rescheduleAll()

        try await rig.settings { $0.dueMinute = 22 * 60 + 30 }
        await rig.scheduler.rescheduleAll()
        #expect(rig.waiting == [
            "before_due 2026-11-25 20:30", "last_call 2026-11-25 22:00",
            "morning 2026-11-26 07:00", "before_due 2026-11-26 20:30", "last_call 2026-11-26 22:00",
        ])
        #expect(try rig.pending(.morning, "2026-11-26").body == "Apps lock until they're done. You have until 10:30 pm.")

        // A later start brings today's morning rung back.
        try await rig.settings { $0.lockFromMinute = 9 * 60 }
        await rig.scheduler.rescheduleAll()
        #expect(rig.waiting.first == "morning 2026-11-25 09:00")
        #expect(rig.waiting.count == 6)
    }

    @Test func aNewDayBringsItsOwnLadderAndItsStreak() async throws {
        let (rig, _, _) = try await rig("22:00")
        await rig.scheduler.rescheduleAll()
        #expect(try rig.pending(.beforeDue, "2026-11-26").title == "2 hours left. Sprig is waiting.")

        // Past midnight the rollover has run and KEPT is opened: the day's rungs name the streak.
        rig.clock.now = at("2026-11-26", "06:30")
        try await rig.graph.prefs.updateSprig { _ in SprigState(level: 3, streakDays: 0) }
        await rig.scheduler.rescheduleAll()
        #expect(rig.waiting == [
            "morning 2026-11-26 07:00", "before_due 2026-11-26 19:00", "last_call 2026-11-26 20:30",
            "morning 2026-11-27 07:00", "before_due 2026-11-27 19:00", "last_call 2026-11-27 20:30",
        ])
        #expect(try rig.pending(.beforeDue, "2026-11-26").title == "2 hours left. Sprig is waiting.")

        try await rig.graph.prefs.updateSprig { _ in SprigState(level: 3, streakDays: 6) }
        await rig.scheduler.rescheduleAll()
        #expect(try rig.pending(.beforeDue, "2026-11-26").title == "2 hours left. 6-day streak on the line.")
        #expect(try rig.pending(.beforeDue, "2026-11-27").title == "2 hours left. Sprig is waiting.")
    }

    @Test func aWindowThatWrapsPastMidnight() async throws {
        // 10:00 pm to 6:00 am: the later rungs fall at 4:00 am and 5:30 am, the morning after.
        let (rig, read, _) = try await rig("21:00")
        try await rig.settings {
            $0.lockFromMinute = 22 * 60
            $0.dueMinute = 6 * 60
        }
        await rig.scheduler.rescheduleAll()
        #expect(rig.waiting == [
            "morning 2026-11-25 22:00", "before_due 2026-11-26 04:00", "last_call 2026-11-26 05:30",
            "morning 2026-11-26 22:00", "before_due 2026-11-27 04:00", "last_call 2026-11-27 05:30",
        ])
        // A rung is named after the day its window starts, not the date it fires on.
        #expect(rig.center.pending.map(\.identifier) == [
            "kept.reminder.morning.2026-11-25", "kept.reminder.before_due.2026-11-25", "kept.reminder.last_call.2026-11-25",
            "kept.reminder.morning.2026-11-26", "kept.reminder.before_due.2026-11-26", "kept.reminder.last_call.2026-11-26",
        ])
        let tonight = try rig.pending(.morning)
        #expect(tonight.title == "2 things today")
        #expect(tonight.body == "Apps lock until they're done. You have until 6:00 am.")
        // Real time to the give-up moment, not minute-of-day arithmetic; a rollover lies before it.
        #expect(try rig.pending(.beforeDue).title == "2 hours left. Sprig is waiting.")
        #expect(try rig.pending(.lastCall).title == "30 minutes left. Sprig is waiting.")

        // 1:00 am, inside the window: the two morning rungs belong to last night's ladder and
        // read today's habits and streak.
        rig.goTo("2026-11-26", "01:00")
        _ = try await rig.graph.actions.complete(habitId: read)
        await rig.scheduler.rescheduleAll()
        #expect(rig.center.pending.compactMap(\.fireAt) == [
            wall("2026-11-26", "04:00"), wall("2026-11-26", "05:30"),
            wall("2026-11-26", "22:00"), wall("2026-11-27", "04:00"), wall("2026-11-27", "05:30"),
            wall("2026-11-27", "22:00"), wall("2026-11-28", "04:00"), wall("2026-11-28", "05:30"),
        ])
        let beforeDue = try rig.pending(.beforeDue)
        #expect(beforeDue.fireAt == wall("2026-11-26", "04:00"))
        #expect(beforeDue.title == "2 hours left. 5-day streak on the line.")
        #expect(beforeDue.body == "1 habit to go. Apps stay locked until then.")
        // Tonight's start is later the same date: today's habits, one left.
        #expect(try rig.pending(.morning, "2026-11-26").title == "1 thing today")

        // 6:00 am: the give-up time has passed; nothing of last night's ladder is left.
        rig.goTo("2026-11-26", "06:00")
        await rig.scheduler.rescheduleAll()
        #expect(rig.center.pending.compactMap(\.fireAt).first == wall("2026-11-26", "22:00"))
        #expect(rig.center.pending.count == 6)
    }

    @Test func aWindowWithNoRoomForTheLaterRungsKeepsOnlyTheMorningOne() async throws {
        let (rig, _, _) = try await rig("06:00")
        try await rig.settings { $0.dueMinute = 7 * 60 + 20 }
        await rig.scheduler.rescheduleAll()
        #expect(rig.waiting == ["morning 2026-11-25 07:00", "morning 2026-11-26 07:00"])
    }

    @Test func theTimeIsTheWallClockOfThePhonesZone() async throws {
        let newYork = try #require(TimeZone(identifier: "America/New_York"))
        let (rig, _, _) = try await rig("18:00", zone: newYork)
        await rig.scheduler.rescheduleAll()
        #expect(rig.waiting.prefix(2) == ["before_due 2026-11-25 19:00", "last_call 2026-11-25 20:30"])
        // An hour later the first of them has fired there.
        rig.goTo("19:00")
        #expect(rig.remindersShowing.map(\.identifier) == ["kept.reminder.before_due.2026-11-25"])
    }

    @Test func withNotificationsNotAllowedNothingIsHandedOver() async throws {
        let (rig, _, _) = try await rig("06:00")
        rig.center.authorization = .denied
        await rig.scheduler.rescheduleAll()
        #expect(rig.center.pending.isEmpty && rig.center.added.isEmpty)
        #expect(rig.ledger.load().isEmpty)

        rig.center.authorization = .notDetermined
        await rig.scheduler.rescheduleAll()
        #expect(rig.center.pending.isEmpty)
        #expect(rig.center.timesAsked == 0, "scheduling must never put the system's question")

        // Allowed later the same day: the run that follows hands them over.
        rig.center.authorization = .authorized
        await rig.scheduler.rescheduleAll()
        #expect(rig.center.pending.count == 6)

        // And taken away again: what was waiting is withdrawn.
        rig.center.authorization = .denied
        await rig.scheduler.rescheduleAll()
        #expect(rig.center.pending.isEmpty)
    }

    @Test func aRungTheSystemRefusesIsNotCountedAsScheduled() async throws {
        let (rig, _, _) = try await rig("06:00")
        rig.center.failing = true
        await rig.scheduler.rescheduleAll()
        #expect(rig.center.pending.isEmpty)
        #expect(rig.ledger.load().isEmpty)
    }

    @Test func aRunThatChangesNothingHandsNothingOver() async throws {
        let (rig, read, _) = try await rig("08:00")
        await rig.scheduler.rescheduleAll()
        #expect(rig.center.added.count == 5)
        await rig.scheduler.rescheduleAll()
        await rig.scheduler.rescheduleAll()
        #expect(rig.center.added.count == 5, "an unchanged rung was withdrawn and handed over again")

        // A tick changes today's two; tomorrow's three are left alone.
        _ = try await rig.graph.actions.complete(habitId: read)
        await rig.scheduler.rescheduleAll()
        #expect(rig.center.added.count == 7)
        #expect(rig.center.added.suffix(2).map(\.identifier) == ["kept.reminder.before_due.2026-11-25", "kept.reminder.last_call.2026-11-25"])
    }

    @Test func manyRunsAtOnceLeaveTheLadderOfTheStateAsItStands() async throws {
        let (rig, read, _) = try await rig("08:00")
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<8 { group.addTask { await rig.scheduler.rescheduleAll() } }
            group.addTask { _ = try? await rig.graph.actions.complete(habitId: read) }
        }
        await rig.scheduler.rescheduleAll()
        #expect(rig.center.pending.count == 5)
        #expect(Set(rig.center.pending.map(\.identifier)).count == 5)
        #expect(try rig.pending(.beforeDue).body == "1 habit to go. Apps stay locked until then.")
    }

    // MARK: - Buttons

    @Test func aPhotoHabitGetsNoButtonAndForcesOpenKept() async throws {
        let (rig, _, _) = try await rig("08:00")
        try await rig.habit("Gym", proof: .photo)
        await rig.scheduler.rescheduleAll()
        let beforeDue = try rig.pending(.beforeDue)
        #expect(beforeDue.body == "3 habits to go. Apps stay locked until then.")
        #expect(rig.buttons(beforeDue) == ["Done: Read", "Done: Run", "Open KEPT"])
        let category = try #require(rig.center.registered.first { $0.identifier == beforeDue.categoryIdentifier })
        // "Open KEPT" brings the app to the front; "Mark done" does not.
        #expect(category.actions.map(\.foreground) == [false, false, true])
        #expect(category.actions.last?.identifier == "kept.action.OPEN_KEPT")
    }

    @Test func atMostThreeButtons() async throws {
        let (rig, _, _) = try await rig("08:00")
        try await rig.habit("Walk")
        try await rig.habit("Stretch")
        await rig.scheduler.rescheduleAll()
        #expect(rig.buttons(try rig.pending(.beforeDue)) == ["Done: Read", "Done: Run", "Open KEPT"])

        // With a photo habit among five, still three: two to tick and the way in.
        try await rig.habit("Gym", proof: .photo)
        await rig.scheduler.rescheduleAll()
        #expect(rig.buttons(try rig.pending(.lastCall)) == ["Done: Read", "Done: Run", "Open KEPT"])
    }

    @Test func onlyPhotoHabitsLeaveOpenKeptAlone() async throws {
        let rig = try await Rig("08:00")
        try await rig.habit("Gym", proof: .photo)
        await rig.scheduler.rescheduleAll()
        #expect(rig.buttons(try rig.pending(.beforeDue)) == ["Open KEPT"])
    }

    @Test func theButtonsOfAReminderStillShowingAreKeptAndTheUnusedForgotten() async throws {
        let (rig, read, _) = try await rig("06:00")
        await rig.scheduler.rescheduleAll()
        let twoButtons = try rig.pending(.morning).categoryIdentifier
        #expect(rig.center.registered.map(\.identifier) == [twoButtons])

        // The morning rung shows; then a habit is ticked in the app.
        rig.goTo("07:30")
        _ = try await rig.graph.actions.complete(habitId: read)
        await rig.scheduler.rescheduleAll()
        let oneButton = try rig.pending(.beforeDue).categoryIdentifier
        #expect(oneButton != twoButtons)
        // The reminder showing keeps its two buttons, and tomorrow's rungs use the same set.
        #expect(Set(rig.center.registered.map(\.identifier)) == [twoButtons, oneButton])

        // A third habit: nothing uses the one-button set any more.
        try await rig.habit("Walk")
        await rig.scheduler.rescheduleAll()
        let today = try rig.pending(.beforeDue).categoryIdentifier
        let tomorrow = try rig.pending(.morning, "2026-11-26").categoryIdentifier
        #expect(Set(rig.center.registered.map(\.identifier)) == [twoButtons, today, tomorrow])
        #expect(!rig.center.registered.map(\.identifier).contains(oneButton))
    }

    // MARK: - What is showing

    @Test func ofSeveralRemindersShowingOnlyTheNewestStays() async throws {
        let (rig, _, _) = try await rig("06:00")
        await rig.scheduler.rescheduleAll()
        // KEPT is not opened all day: each rung arrives under its own identifier.
        rig.goTo("20:45")
        #expect(rig.remindersShowing.count == 3)

        await rig.scheduler.rescheduleAll()
        #expect(rig.remindersShowing.map(\.identifier) == ["kept.reminder.last_call.2026-11-25"])
    }

    @Test func aReminderShowingIsLeftAloneByATickThatDoesNotFinishTheDay() async throws {
        let (rig, read, run) = try await rig("06:00")
        await rig.scheduler.rescheduleAll()
        rig.goTo("07:30")
        _ = try await rig.graph.actions.complete(habitId: read)
        await rig.scheduler.rescheduleAll()
        // As on Android, where only the next rung or a button redraws it.
        #expect(rig.remindersShowing.map(\.title) == ["2 things today"])

        _ = try await rig.graph.actions.complete(habitId: run)
        #expect(rig.remindersShowing.isEmpty, "the day is done and the reminder still shows")
    }

    // MARK: - reminder_fired

    @Test func aRungThatFiredIsReportedOnceTheNextTimeKeptRuns() async throws {
        let (rig, _, _) = try await rig("06:00")
        await rig.scheduler.rescheduleAll()
        #expect(rig.analytics.events.isEmpty)

        rig.goTo("07:30")
        await rig.scheduler.rescheduleAll()
        #expect(rig.analytics.events == [.init(name: "reminder_fired", properties: ["kind": .string("morning")])])
        await rig.scheduler.rescheduleAll()
        #expect(rig.analytics.events.count == 1)

        // Not opened again until late: both of the others are reported, in the order they fired.
        rig.goTo("23:00")
        await rig.scheduler.rescheduleAll()
        #expect(rig.analytics.named("reminder_fired").map(\.properties) == [
            ["kind": .string("morning")], ["kind": .string("before_due")], ["kind": .string("last_call")],
        ])
    }

    @Test func aRungWithdrawnBeforeItsTimeIsNotReported() async throws {
        let (rig, read, run) = try await rig("06:00")
        await rig.scheduler.rescheduleAll()
        // The day is finished before the lock even starts.
        _ = try await rig.graph.actions.complete(habitId: read)
        _ = try await rig.graph.actions.complete(habitId: run)
        await rig.scheduler.rescheduleAll()

        rig.goTo("21:30")
        await rig.scheduler.rescheduleAll()
        #expect(rig.analytics.events.isEmpty)
        #expect(rig.remindersShowing.isEmpty)
    }

    @Test func switchingRemindersOffDoesNotLoseTheReportOfOneThatAlreadyFired() async throws {
        let (rig, _, _) = try await rig("06:00")
        await rig.scheduler.rescheduleAll()
        rig.goTo("07:30")
        try await rig.settings { $0.remindersEnabled = false }
        await rig.scheduler.clear()
        #expect(rig.ledger.load() == [ScheduledRung(kind: "morning", at: at("2026-11-25", "07:00").toEpochMilli())])

        rig.goTo("21:30")
        await rig.scheduler.rescheduleAll()
        #expect(rig.analytics.named("reminder_fired").map(\.properties) == [["kind": .string("morning")]])
    }

    @Test func aProcessWithNoAnalyticsLeavesTheReportToTheApp() async throws {
        let (rig, _, _) = try await rig("06:00")
        // As the monitor extension would build it: the same ledger, nobody to report to.
        let inExtension = ReminderScheduler(
            habits: rig.graph.habits, prefs: rig.graph.prefs, notifications: rig.notifications, time: rig.graph.time,
            analytics: nil, ledger: rig.ledger
        )
        await rig.scheduler.rescheduleAll()
        rig.goTo("2026-11-26", "00:05")
        await inExtension.rescheduleAll()
        #expect(rig.analytics.events.isEmpty)
        #expect(rig.ledger.load().prefix(3).map(\.kind) == ["morning", "before_due", "last_call"])
        #expect(rig.center.pending.count == 6)

        rig.goTo("2026-11-26", "07:30")
        await rig.scheduler.rescheduleAll()
        #expect(rig.analytics.named("reminder_fired").map(\.properties) == [
            ["kind": .string("morning")], ["kind": .string("before_due")], ["kind": .string("last_call")], ["kind": .string("morning")],
        ])
    }

    // MARK: - Must-do rides along

    @Test func theMustDoNoticeIsKeptInLineOnEveryRunAndIgnoresTheRemindersSwitch() async throws {
        let (rig, _, _) = try await rig("06:00", mustDoRidesAlong: true)
        let goal = try await rig.weeklyGoal()
        try await rig.settings { $0.remindersEnabled = false }
        await rig.scheduler.rescheduleAll()
        #expect(rig.showing.isEmpty, "posted before the lock window opened")

        rig.goTo("07:00")
        await rig.scheduler.rescheduleAll()
        let notice = try rig.showing.single()
        #expect(notice.identifier == "kept.must_do.\(goal)")
        #expect(notice.title == "No exercise yet this week")
        #expect(notice.userInfo["route"] == "home")
        #expect(rig.center.pending.isEmpty)

        // Switching reminders off takes the reminders down, not this.
        await rig.scheduler.clear()
        #expect(rig.showing.count == 1)

        // The session is logged: it no longer holds, and comes down.
        #expect(try await rig.graph.actions.logWeekly(goal))
        await rig.scheduler.rescheduleAll()
        #expect(rig.showing.isEmpty)
    }

    // MARK: - The decision alone

    private func state(remaining: Int = 2, streak: Int = 5, enabled: Bool = true) -> ReminderSchedule.State {
        let habits = [ReminderPlan.Habit(id: 1, title: "Read"), ReminderPlan.Habit(id: 2, title: "Run")]
        return ReminderSchedule.State(
            onboardingDone: true, remindersEnabled: enabled, lockFromMinute: 7 * 60, dueMinute: 21 * 60,
            habits: habits, remaining: Array(habits.suffix(remaining)), streakDays: streak
        )
    }

    @Test func howFarAheadIsTheCallersChoice() {
        let now = at("2026-11-25", "12:00")
        let today = LocalDate.of(2026, 11, 25)
        #expect(ReminderSchedule.rungs(now: now, today: today, zone: .gmt, state: state(), daysAhead: 0).map(\.at) == [
            at("2026-11-25", "19:00"), at("2026-11-25", "20:30"),
        ])
        let week = ReminderSchedule.rungs(now: now, today: today, zone: .gmt, state: state(), daysAhead: 7)
        #expect(week.count == 2 + 7 * 3)
        #expect(week.last?.day == LocalDate.of(2026, 12, 2))
        #expect(Set(week.dropFirst(2).filter { $0.kind != .morning }.map(\.title)) == ["2 hours left. Sprig is waiting.", "30 minutes left. Sprig is waiting."])
        #expect(ReminderSchedule.rungs(now: now, today: today, zone: .gmt, state: state(enabled: false), daysAhead: 7).isEmpty)
    }

    @Test func aRungCarriesItsLadderDayItsWordsAndItsButtons() throws {
        let rungs = ReminderSchedule.rungs(now: at("2026-11-25", "19:30"), today: LocalDate.of(2026, 11, 25), zone: .gmt, state: state(remaining: 1, streak: 0))
        let lastCall = try #require(rungs.first)
        #expect(lastCall == ReminderSchedule.Rung(
            kind: .lastCall, day: LocalDate.of(2026, 11, 25), at: at("2026-11-25", "20:30"),
            title: "30 minutes left. Sprig is waiting.", body: "1 habit to go. Apps stay locked until then.",
            actions: [ReminderPlan.Action(habitId: 2, label: "Mark done")], openApp: false
        ))
        #expect(rungs.count == 4)
    }
}
