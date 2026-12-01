// The Kotlin tests of NotificationDayCompletion are the last two of MustDoNotifierTest (ported in
// MustDoNotifierTests). These add the gate itself: nothing is announced while KEPT is in front.

import Foundation
import KeptCore
import KeptData
import Testing
@testable import KeptNotify

/// What Notification Centre does when the day is finished. Wednesday 25 November 2026, 9:00 am,
/// with a reminder showing.
struct NotificationDayCompletionTests {
    private func rig(_ hhmm: String = "09:00") async throws -> (Rig, read: Int) {
        let rig = try await Rig(hhmm)
        let read = try await rig.habit("Read")
        _ = await rig.notifications.reminder(kind: .morning, title: "1 thing today", body: "b")
        return (rig, read)
    }

    private func dayDone(_ rig: Rig) -> Bool { rig.showing.contains { $0.identifier == KeptNotifications.idDayDone } }

    @Test func finishedWithNothingOfKeptOnScreenItIsAnnouncedAndTheReminderGoes() async throws {
        let (rig, read) = try await rig()
        _ = try await rig.graph.actions.complete(habitId: read, source: .notification)
        #expect(rig.showing.map(\.identifier) == ["kept.day_done"])
    }

    @Test func finishedWithKeptInFrontTheReminderGoesAndNothingIsAnnounced() async throws {
        let (rig, read) = try await rig()
        rig.foreground.set(true)
        _ = try await rig.graph.actions.complete(habitId: read)
        #expect(rig.showing.isEmpty)
        // The celebration is the app's to show.
        #expect(try await rig.graph.prefs.currentSettings().celebrationPendingDate == "2026-11-25")

        // Back in the background, an undo and a second finish announce it.
        rig.foreground.set(false)
        _ = try await rig.graph.actions.undo(read)
        _ = try await rig.graph.actions.complete(habitId: read)
        #expect(dayDone(rig))
    }

    @Test func onAMustDoDayTheLastHabitTakesTheReminderDownAndTheSessionAnnouncesTheDay() async throws {
        let (rig, read) = try await rig()
        let goal = try await rig.weeklyGoal()
        _ = try await rig.graph.actions.complete(habitId: read)
        // The habits are done but the session still holds the lock: the apps are not open.
        #expect(rig.showing.isEmpty)

        #expect(try await rig.graph.actions.logWeekly(goal))
        #expect(rig.showing.map(\.identifier) == ["kept.day_done"])
    }

    @Test func aHabitTickedLateFinishesNothing() async throws {
        let (rig, read) = try await rig("21:30")
        _ = try await rig.graph.actions.complete(habitId: read)
        #expect(!dayDone(rig))
        // The reminder is left to the scheduler, which finds no habit outstanding.
        await rig.scheduler.rescheduleAll()
        #expect(rig.showing.isEmpty)
    }

    @Test func aMustDoSessionPastTheGiveUpTimeNoLongerHoldsTheAnnouncementBack() async throws {
        let (rig, _) = try await rig("21:30")
        try await rig.weeklyGoal()
        let reactor = NotificationDayCompletion(notifications: rig.notifications, foreground: rig.foreground, database: rig.graph.database, time: rig.graph.time)
        try await reactor.onDayCompleted()
        #expect(dayDone(rig))
    }

    @Test func theHabitsDoneOnAnOpenDayOnlyTakeTheReminderDown() async throws {
        let (rig, _) = try await rig()
        _ = await rig.notifications.mustDo(goalId: 1, title: "No exercise yet this week", body: "b")
        let reactor = NotificationDayCompletion(notifications: rig.notifications, foreground: rig.foreground, database: rig.graph.database, time: rig.graph.time)
        try await reactor.onHabitsDoneDayOpen()
        #expect(rig.showing.map(\.identifier) == ["kept.must_do.1"])
    }

    @Test func theForegroundSignalStartsInTheBackground() {
        let signal = AppForeground()
        #expect(!signal.isForeground)
        signal.set(true)
        #expect(signal.isForeground)
        signal.set(false)
        #expect(!signal.isForeground)
    }
}
