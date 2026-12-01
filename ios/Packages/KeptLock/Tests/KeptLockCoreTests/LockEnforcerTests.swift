import Foundation
import KeptCore
import KeptData
import KeptLockCore
import Testing

private typealias N = LockActivityNames

/// `LockEnforcer.refresh()` over the real data layer (in memory) and a fake Screen Time: the
/// shield, the schedules, the shield's words and the protection gap follow the stored state.
struct LockEnforcerTests {
    @Test func aHabitLeftInsideTheWindowPutsTheShieldUp() async throws {
        let rig = try await LockRig(at(9, 0))
        try await rig.addHabit()
        let plan = await rig.enforcer.apply()
        #expect(plan?.reason == .daily)
        #expect(rig.system.shielded)
        #expect(rig.surface.readFace() == .habits)
        #expect(rig.system.monitoredNames == [N.daily, N.rollover])
        #expect(try await rig.gapsToday() == 0)
    }

    @Test func tickingTheLastHabitTakesTheShieldDownAtOnce() async throws {
        let rig = try await LockRig(at(9, 0))
        let read = try await rig.addHabit()
        await rig.enforcer.refresh()
        #expect(rig.system.shielded)
        _ = try await rig.graph.actions.complete(habitId: read)
        await rig.enforcer.refresh()
        #expect(!rig.system.shielded)
        // Undo brings it back.
        _ = try await rig.graph.actions.undo(read)
        await rig.enforcer.refresh()
        #expect(rig.system.shielded)
    }

    @Test func theShieldFollowsTheClockThroughTheWindow() async throws {
        let rig = try await LockRig(at(6, 59))
        try await rig.addHabit()
        await rig.enforcer.refresh()
        #expect(!rig.system.shielded, "before the lock start")
        rig.clock.now = at(7, 0)
        await rig.enforcer.refresh()
        #expect(rig.system.shielded, "the daily schedule's start wakes the monitor, which refreshes")
        rig.clock.now = at(21, 0)
        await rig.enforcer.refresh()
        #expect(!rig.system.shielded, "the give-up time")
    }

    @Test func theShieldGoesUpWithTheStoredExceptions() async throws {
        let rig = try await LockRig(at(9, 0))
        try await rig.addHabit()
        await rig.enforcer.refresh()
        #expect(rig.system.snapshot.shield == .some(nil), "no exceptions picked")
        let selection = Data("an encoded selection".utf8)
        try await rig.graph.lock.setExceptions(selection: selection, count: 2)
        await rig.enforcer.refresh()
        #expect(rig.system.snapshot.shield == .some(selection))
    }

    @Test func aRefreshThatFindsEverythingAsPlannedRegistersNothingAgain() async throws {
        let rig = try await LockRig(at(9, 0))
        try await rig.addHabit()
        await rig.enforcer.refresh()
        let first = rig.system.snapshot
        let written = try FileManager.default.attributesOfItem(atPath: rig.surface.faceURL.path)[.modificationDate] as? Date
        for _ in 0..<3 { await rig.enforcer.refresh() }
        let after = rig.system.snapshot
        #expect(after.started == first.started, "registering a schedule wakes the monitor, which refreshes: it must end there")
        #expect(after.stopped.isEmpty)
        let rewritten = try FileManager.default.attributesOfItem(atPath: rig.surface.faceURL.path)[.modificationDate] as? Date
        #expect(written == rewritten, "the shield's words are only written when they change")
    }

    @Test func changingTheLockWindowRegistersThatScheduleAgainAndNoOther() async throws {
        let rig = try await LockRig(at(9, 0))
        try await rig.addHabit()
        await rig.enforcer.refresh()
        try await rig.settings { $0.dueMinute = 20 * 60 }
        await rig.enforcer.refresh()
        let moved = daily(N.daily, time(7, 0), time(20, 0))
        #expect(rig.system.snapshot.stopped == [N.daily])
        #expect(rig.system.snapshot.started.last == moved)
        #expect(rig.system.snapshot.started.count == 3, "daily, rollover, then daily again")
        #expect(rig.system.monitoredSchedules().contains(moved))
    }

    @Test func switchingNightLockdownOnAndOffAddsAndRemovesItsSchedules() async throws {
        let rig = try await LockRig(at(9, 0))
        await rig.enforcer.refresh()
        try await rig.settings { $0.nightLockEnabled = true }
        await rig.enforcer.refresh()
        #expect(rig.system.monitoredNames == [N.daily, N.night, N.nightSecond, N.rollover])
        try await rig.settings { $0.nightLockEnabled = false }
        await rig.enforcer.refresh()
        #expect(rig.system.monitoredNames == [N.daily, N.rollover])
    }

    @Test func nightLockdownShieldsWithNoHabitLeftAndSaysWhenAppsOpen() async throws {
        let rig = try await LockRig(at(23, 30))
        try await rig.settings { $0.nightLockEnabled = true }
        let plan = await rig.enforcer.apply()
        #expect(plan?.reason == .night)
        #expect(rig.system.shielded)
        #expect(rig.surface.readFace() == ShieldFace(headline: "It's shutdown time.", line: "Apps open at 7:00 am.", icon: .sleep))
        rig.clock.now = at(7, 0, on: wednesday.plusDays(1))
        await rig.enforcer.refresh()
        #expect(!rig.system.shielded)
    }

    @Test func aWeeklyGoalsMustDoSessionShieldsAndNamesTheWeek() async throws {
        // A goal set on Sunday at 4 a week, nothing logged by Wednesday: 4 days are left for 4.
        let rig = try await LockRig(at(9, 0, on: sunday))
        let goalId = try #require(try await rig.graph.weeklyGoals.addGoal(title: "Exercise", daysPerWeek: 4))
        await rig.enforcer.refresh()
        #expect(!rig.system.shielded, "the day a goal is set never locks")
        rig.clock.now = at(9, 0)
        await rig.enforcer.refresh()
        #expect(rig.system.shielded)
        #expect(rig.surface.readFace() == ShieldFace(
            headline: "4 days left, 4 to go.", line: "No exercise yet this week. Do today's session to unlock.", icon: .guard
        ))
        _ = try await rig.graph.actions.logWeekly(goalId)
        await rig.enforcer.refresh()
        #expect(!rig.system.shielded)
    }

    @Test func aBreakLiftsTheShieldAndSchedulesItsOwnEnd() async throws {
        let rig = try await LockRig(at(9, 0))
        try await rig.addHabit()
        await rig.enforcer.refresh()
        _ = try await rig.graph.lock.breakLock()
        let paused = await rig.enforcer.apply()
        #expect(!rig.system.shielded)
        #expect(paused?.pausedUntil == at(9, 30))
        #expect(rig.system.monitoredSchedules().contains(LockSchedule(name: N.breakEnd, start: time(9, 15), end: time(9, 30), repeats: false)))

        // Half way through, another refresh leaves the break's schedule alone.
        rig.clock.now = at(9, 20)
        let startedBefore = rig.system.snapshot.started.count
        await rig.enforcer.refresh()
        #expect(rig.system.snapshot.started.count == startedBefore)
        #expect(!rig.system.shielded)

        // The schedule's end wakes the monitor: the lock is back and the schedule is gone.
        rig.clock.now = at(9, 30)
        await rig.enforcer.refresh()
        #expect(rig.system.shielded)
        #expect(rig.system.monitoredNames == [N.daily, N.rollover])
    }

    @Test func endingABreakEarlyBringsTheShieldBack() async throws {
        let rig = try await LockRig(at(9, 0))
        try await rig.addHabit()
        _ = try await rig.graph.lock.breakLock()
        await rig.enforcer.refresh()
        #expect(!rig.system.shielded)
        rig.clock.now = at(9, 5)
        try await rig.graph.lock.endBreakEarly()
        await rig.enforcer.refresh()
        #expect(rig.system.shielded)
        #expect(!rig.system.monitoredNames.contains(N.breakEnd))
    }

    @Test func beforeOnboardingIsDoneNothingIsShieldedOrScheduled() async throws {
        let rig = try await LockRig(at(9, 0))
        try await rig.addHabit()
        await rig.enforcer.refresh()
        #expect(rig.system.shielded)
        try await rig.settings { $0.onboardingDone = false }
        await rig.enforcer.refresh()
        #expect(!rig.system.shielded)
        #expect(rig.system.monitoredNames.isEmpty)
    }

    // MARK: Screen Time access

    @Test func accessOffWhileTheDailyLockIsDueRecordsOneGapForTheDay() async throws {
        let rig = try await LockRig(at(9, 0))
        try await rig.addHabit()
        rig.system.access = .off
        let plan = await rig.enforcer.apply()
        #expect(plan?.gap != nil)
        #expect(try await rig.gapsToday() == 1)
        #expect(try await rig.graph.lock.currentState().unprotectedToday)
        #expect(try await rig.graph.days.get(wednesday)?.unprotected == true)
        #expect(rig.gaps.all == ["Screen Time access was off"])

        // Still off an hour later, and on every refresh between: the day is marked once.
        rig.clock.now = at(10, 0)
        for _ in 0..<3 { await rig.enforcer.refresh() }
        #expect(try await rig.gapsToday() == 1)
        #expect(rig.gaps.all.count == 1)
    }

    @Test func theNextDayWithAccessStillOffIsMarkedAfresh() async throws {
        let rig = try await LockRig(at(9, 0))
        try await rig.addHabit()
        rig.system.access = .off
        await rig.enforcer.refresh()
        let thursday = wednesday.plusDays(1)
        // Overnight, outside the window: nothing.
        rig.clock.now = at(2, 0, on: thursday)
        await rig.enforcer.refresh()
        #expect(try await rig.gapsToday() == 0)
        rig.clock.now = at(8, 0, on: thursday)
        await rig.enforcer.refresh()
        #expect(try await rig.gapsToday() == 1)
        #expect(rig.gaps.all.count == 2)
    }

    @Test func accessOffOnlyWhileNightLockdownHoldsRecordsNothing() async throws {
        let rig = try await LockRig(at(23, 30))
        try await rig.addHabit()
        try await rig.settings { $0.nightLockEnabled = true }
        rig.system.access = .off
        let plan = await rig.enforcer.apply()
        #expect(plan?.reason == .night)
        #expect(try await rig.gapsToday() == 0)
        #expect(rig.gaps.all.isEmpty)
    }

    @Test func anAnswerThatCannotBeTrustedRecordsNothing() async throws {
        let rig = try await LockRig(at(9, 0))
        try await rig.addHabit()
        rig.system.access = .unknown
        await rig.enforcer.refresh()
        #expect(try await rig.gapsToday() == 0)
        #expect(rig.system.shielded, "the shield is still asked for")
    }

    @Test func accessComingBackDoesNotClearTheDaysMark() async throws {
        let rig = try await LockRig(at(9, 0))
        try await rig.addHabit()
        rig.system.access = .off
        await rig.enforcer.refresh()
        rig.system.access = .granted
        await rig.enforcer.refresh()
        #expect(try await rig.gapsToday() == 1)
        #expect(rig.system.shielded)
    }

    @Test func schedulesScreenTimeRefusesAreTriedAgainOnTheNextRefresh() async throws {
        let rig = try await LockRig(at(9, 0))
        try await rig.addHabit()
        rig.system.startError = FakeScreenTime.Refused()
        await rig.enforcer.refresh()
        #expect(rig.system.monitoredNames.isEmpty)
        #expect(rig.system.shielded, "a refused schedule does not stop the shield being asked for")
        // Access is granted: the refresh the app makes then registers them.
        rig.system.startError = nil
        await rig.enforcer.refresh()
        #expect(rig.system.monitoredNames == [N.daily, N.rollover])
    }

    @Test func anEnforcerThatDoesNotRegisterOnlyStopsWhatIsOver() async throws {
        // The monitor extension's enforcer.
        let rig = try await LockRig(at(9, 0))
        try await rig.addHabit()
        let monitor = LockEnforcer(graph: rig.graph, system: rig.system, surface: rig.surface, registersSchedules: false)
        await monitor.refresh()
        #expect(rig.system.shielded)
        #expect(rig.system.snapshot.started.isEmpty, "nothing monitored, and still it registers nothing")

        // The app registered a break's schedule and a window that has since been moved.
        _ = try await rig.graph.lock.breakLock()
        await rig.enforcer.refresh()
        try await rig.settings { $0.dueMinute = 20 * 60 }
        let registered = rig.system.snapshot.started.count
        rig.clock.now = at(9, 30)
        await monitor.refresh()
        #expect(rig.system.snapshot.stopped == [N.breakEnd], "the break is over; the moved window is the app's to register again")
        #expect(rig.system.snapshot.started.count == registered)
        #expect(rig.system.monitoredSchedules().contains(daily(N.daily, time(7, 0), time(21, 0))))
        #expect(rig.system.shielded)
    }

    // MARK: Passes

    @Test func refreshesCalledTogetherRunOneAfterAnother() async throws {
        let rig = try await LockRig(at(9, 0))
        try await rig.addHabit()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<8 { group.addTask { await rig.enforcer.refresh() } }
        }
        #expect(rig.system.snapshot.mostInAccess == 1)
        #expect(rig.system.snapshot.shieldCalls == 8, "each call makes its own pass, after whatever was stored before it")
        #expect(rig.system.snapshot.started.count == 2)
    }

    @Test func aRefreshFinishesEvenIfItsCallerIsCancelled() async throws {
        let rig = try await LockRig(at(9, 0))
        try await rig.addHabit()
        let caller = Task { await rig.enforcer.refresh() }
        caller.cancel()
        await caller.value
        await rig.enforcer.refresh()
        #expect(rig.system.shielded)
        #expect(rig.system.snapshot.shieldCalls == 2)
    }

    @Test func itIsTheDataLayersLockEnforcingSeam() async throws {
        let rig = try await LockRig(at(9, 0))
        try await rig.addHabit()
        let seam: any LockEnforcing = rig.enforcer
        await seam.refresh()
        #expect(rig.system.shielded)
    }

    @Test func withNowhereToWriteTheShieldsWordsTheShieldStillGoesUp() async throws {
        let rig = try await LockRig(at(9, 0))
        try await rig.addHabit()
        let enforcer = LockEnforcer(graph: rig.graph, system: rig.system, surface: nil)
        await enforcer.refresh()
        #expect(rig.system.shielded)
    }
}
