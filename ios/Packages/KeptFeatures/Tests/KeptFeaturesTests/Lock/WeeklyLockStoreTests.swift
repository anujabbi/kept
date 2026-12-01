import Foundation
import KeptAnalytics
import KeptCore
import KeptData
import Testing
@testable import KeptFeatures

/// The must-do lock against what is stored (issue #165, story #175): the real repositories and
/// `LockViewModel` on an in-memory store, with a clock the test moves. The goal is "Exercise,
/// 4 days a week", set on 1 November; the week is Sunday 22 to Saturday 28 November 2026, the
/// window 7:00 am to 9:00 pm, and the one daily habit ("Read") is ticked unless a test says
/// otherwise.
@MainActor
struct WeeklyLockStoreTests {
    // Wednesday 25 November 2026, 9:00 am: example A's day, inside the window.
    private let clock = TestClock(lockInstant("2026-11-25T09:00:00Z"))
    private let analytics = LockRecorder()
    private let deps: Dependencies
    private let readId: Int
    /// What Android's lock policy is asked about. No app is named on iPhone; any name gives the lock's own answer.
    private let blocked = "com.android.chrome"

    private var time: TimeSource { deps.time }
    private var habits: HabitRepository { deps.habits }
    private var weekly: WeeklyGoalRepository { deps.weeklyGoals }
    private var lock: LockRepository { deps.lock }
    private var sprig: SprigRepository { deps.sprig }
    private var prefs: KeptPreferences { deps.prefs }

    init() async throws {
        deps = try lockDependencies(clock, analytics)
        try await deps.prefs.updateSettings { var s = $0; s.onboardingDone = true; return s }
        readId = try await deps.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
        _ = try await deps.habits.markDone(habitId: readId)
    }

    /// Moves the clock, and ticks the daily habit for that day so only the weekly goal is in question.
    private func at(_ day: String, _ time: String = "09:00") async throws {
        clock.now = lockInstant("\(day)T\(time):00Z")
        _ = try await habits.markDone(habitId: readId)
    }

    /// A goal set on 1 November, so every day of this week counts in full.
    private func goal(_ title: String = "Exercise", days: Int = 4) async throws -> Int {
        try await deps.graph.database.weeklyGoalDao().insert(
            WeeklyGoalEntity(title: title, iconKey: "run", daysPerWeek: days, createdAt: 0, effectiveFrom: "2026-11-01", sortOrder: days)
        )
    }

    private func logOn(_ goalId: Int, _ day: String) async throws {
        let back = clock.now
        clock.now = lockInstant("\(day)T09:00:00Z")
        #expect(try await weekly.logToday(goalId))
        clock.now = back
    }

    private func entries() async throws -> [String] {
        try await deps.graph.database.weeklyGoalEntryDao().between(from: "2026-01-01", to: "2027-12-31").map { "\($0.goalId)@\($0.date)" }.sorted()
    }

    private func snapshot() async throws -> LockPolicy.Snapshot { try await lock.currentState().snapshot(hardAllowlist: [], launchable: nil) }
    private func locked() async throws -> Bool { LockPolicy.shouldLock(pkg: blocked, now: time.now(), localTime: time.localTime(), s: try await snapshot()) }
    private func reason() async throws -> LockReason? { LockPolicy.lockReason(now: time.now(), localTime: time.localTime(), s: try await snapshot()) }

    /// The lock screen's state right now, as `LockViewModel.state` computes it.
    private func ui() async throws -> LockUi {
        let states = lockUiFlow(lockState: lock.observeState(), sprig: lockOne(try await sprig.current()), ticker: lockOne(0), time: time)
        for await state in states { return state }
        throw CancellationError()
    }

    private func viewModel() -> LockViewModel {
        LockViewModel(deps: deps, breakTimer: TestBreakClock().timer(MemoryBreakTimerStore()))
    }

    // MARK: Example A

    @Test func exampleAWednesdayWithNothingLoggedLocksAndShowsTheWeeklyScreen() async throws {
        _ = try await goal()
        #expect(try await lock.currentState().weeklyMustDoIncomplete)
        #expect(try await locked())
        #expect(try await reason() == .daily)
        let ui = try await ui()
        #expect(ui.mode == .locked)
        #expect(ui.kind == .weekly)
        let weekly = try #require(ui.weekly)
        #expect(weekly.headline == "4 days left, 4 to go.")
        #expect(weekly.line == "No exercise yet this week. Do today's session to unlock.")
        #expect(weekly.button == "Mark today's exercise done")
    }

    @Test func markingTodaysExerciseDoneLogsOneSessionLiftsTheLockAndOpensTheApp() async throws {
        let id = try await goal()
        let vm = viewModel()
        var opened = 0
        vm.markWeeklyDone(goalId: id) { opened += 1 }
        try await lockAwait("the screen to close") { opened == 1 }
        #expect(try await entries() == ["\(id)@2026-11-25"])
        #expect(try await !locked())
        let week = try #require(try await weekly.thisWeek().first).week
        #expect(try await weekly.thisWeek().count == 1)
        #expect("\(week.done) of \(week.target)" == "1 of 4")
        // A second tap stores nothing: one session a day counts.
        #expect(try await !weekly.logToday(id))
        #expect(try await entries().count == 1)
        #expect(opened == 1)
    }

    @Test func itIsNotLockedBeforeTheWindowOrAfterTheGiveUpTimeAndTheScreenGoesAway() async throws {
        _ = try await goal()
        try await at("2026-11-25", "06:59")
        #expect(try await !locked())
        try await at("2026-11-25", "21:00")
        #expect(try await !locked())
        #expect(try await lock.currentState().weeklyMustDoIncomplete, "still a must-do day, but the lock is over")
        #expect(try await ui().mode == .dismiss)
        try await at("2026-11-25", "20:59")
        #expect(try await locked())
    }

    // MARK: Examples B, C, D and the edges

    @Test func exampleBOneSessionOnSundayMondayDoesNotLock() async throws {
        let id = try await goal()
        try await logOn(id, "2026-11-22")
        try await at("2026-11-23")
        #expect(try await !lock.currentState().weeklyMustDoIncomplete)
        #expect(try await !locked())
    }

    @Test func exampleCThursdayAndFridayLockTheNextSundayDoesNot() async throws {
        let id = try await goal()
        try await logOn(id, "2026-11-25")
        try await at("2026-11-26")
        #expect(try await locked())
        #expect(try await ui().weekly?.headline == "3 days left, 3 to go.")
        #expect(try await ui().weekly?.line == "1 of 4 done. Do today's session to unlock.")
        // Thursday skipped past the give-up time: Friday needs 3 in 2 days.
        try await at("2026-11-27")
        #expect(try await locked())
        #expect(try await ui().weekly?.headline == "2 days left, 3 to go.")
        #expect(try await ui().weekly?.line == "You can't hit 4 this week, but today still counts.")
        try await at("2026-11-29")
        #expect(try await !lock.currentState().weeklyMustDoIncomplete)
        #expect(try await !locked())
    }

    @Test func exampleD4DoneByThursdayFridayAndSaturdayNeverLock() async throws {
        let id = try await goal()
        for d in ["22", "23", "24", "26"] { try await logOn(id, "2026-11-\(d)") }
        for d in ["27", "28"] {
            try await at("2026-11-\(d)")
            #expect(try await !locked(), "the \(d)th")
        }
    }

    @Test func target7LocksEveryDayUntilThatDaysSessionIsLogged() async throws {
        let id = try await goal(days: 7)
        for d in 22...28 {
            try await at("2026-11-\(d)")
            #expect(try await locked(), "the \(d)th before its session")
            #expect(try await weekly.logToday(id))
            #expect(try await !locked(), "the \(d)th after its session")
        }
    }

    @Test func aGoalCreatedTodayDoesNotLockTodayAndLocksTomorrow() async throws {
        _ = try await weekly.addGoal(title: "Exercise", daysPerWeek: 7)
        #expect(try await !locked())
        try await at("2026-11-26")
        #expect(try await locked())
        #expect(try await ui().weekly?.headline == "3 days left, 3 to go.")
    }

    @Test func aSaturdayMustDoDayReadsInTheSingular() async throws {
        let id = try await goal()
        for d in ["22", "23", "24"] { try await logOn(id, "2026-11-\(d)") }
        try await at("2026-11-28")
        #expect(try await locked())
        #expect(try await ui().weekly?.headline == "1 day left, 1 to go.")
    }

    // MARK: undo, edits, removal

    @Test func undoingTodaysSessionBringsTheLockBack() async throws {
        let id = try await goal()
        #expect(try await weekly.logToday(id))
        #expect(try await !locked())
        #expect(try await weekly.undoToday(id))
        #expect(try await locked())
        #expect(try await entries() == [])
    }

    @Test func lowering4To2LiftsTheLockAndRaisingItBackLocksAgain() async throws {
        let id = try await goal()
        #expect(try await locked())
        #expect(try await weekly.updateGoal(id: id, title: "Exercise", daysPerWeek: 2, targetValue: nil, unit: nil))
        #expect(try await !locked(), "needs 2 with 4 days left")
        #expect(try await weekly.updateGoal(id: id, title: "Exercise", daysPerWeek: 4, targetValue: nil, unit: nil))
        #expect(try await locked(), "raised: today is a must-do day again")
    }

    @Test func deletingTheGoalLiftsTheLock() async throws {
        let id = try await goal()
        #expect(try await locked())
        try await weekly.removeGoal(id)
        #expect(try await !locked())
        #expect(try await !lock.currentState().weeklyMustDoIncomplete)
    }

    @Test func aGoalRemovedWhileItsLockScreenIsUpTheScreenRecomputesAndNoSessionIsLogged() async throws {
        let id = try await goal()
        let vm = viewModel()
        #expect(try await ui().kind == .weekly)
        // Removed from Settings while the lock screen still shows its button.
        try await weekly.removeGoal(id)
        #expect(try await ui().weekly == nil, "nothing is left of the weekly variant")
        #expect(try await ui().mode == .open, "the habits were done in time, so the screen opens")
        // The stale button is tapped anyway: the repository reports it and nothing is stored.
        #expect(try await !weekly.logToday(id))
        var opened = 0
        vm.markWeeklyDone(goalId: id) { opened += 1 }
        try await lockAwait("the tap to be answered") { opened == 1 }
        #expect(try await entries() == [])
        #expect(try await !locked())
    }

    @Test func anEditOfAGoalThatWasRemovedElsewhereReportsItAndChangesNothing() async throws {
        let id = try await goal()
        try await weekly.removeGoal(id)
        #expect(try await !weekly.updateGoal(id: id, title: "Exercise", daysPerWeek: 2, targetValue: nil, unit: nil))
        var goals: [WeeklyGoalEntity]?
        for await now in weekly.observeGoals() {
            goals = now
            break
        }
        #expect(goals == [])
        #expect(try await deps.graph.database.weeklyGoalDao().byId(id)?.daysPerWeek == 4)
    }

    // MARK: more than one reason

    @Test func twoGoalsMustDoOnOneDayTheFirstTapKeepsTheLockTheSecondOpensTheApp() async throws {
        let exercise = try await goal("Exercise", days: 4)
        let practice = try await goal("Practice", days: 7)
        for d in ["22", "23", "24"] { try await logOn(practice, "2026-11-\(d)") }
        #expect(try await lock.currentState().weeklyMustDo.map(\.id) == [exercise, practice])
        #expect(try await ui().weekly?.button == "Mark today's exercise done")
        let vm = viewModel()
        var opened = 0
        vm.markWeeklyDone(goalId: exercise) { opened += 1 }
        try await lockAwait("the first session to be stored") { try await entries().contains("\(exercise)@2026-11-25") && !vm.openingApp }
        #expect(opened == 0, "the lock still holds for Practice")
        #expect(try await locked())
        #expect(try await ui().weekly?.button == "Mark today's practice done")
        #expect(try await ui().weekly?.line == "3 of 7 done. Do today's session to unlock.")
        vm.markWeeklyDone(goalId: practice) { opened += 1 }
        try await lockAwait("the screen to close") { opened == 1 }
        #expect(try await !locked())
    }

    @Test func aHabitAndAMustDoSessionTickingOnlyTheHabitKeepsTheLockLoggingTheSessionTooLiftsIt() async throws {
        let id = try await goal()
        _ = try await habits.undo(readId)
        let both = try await ui()
        #expect(both.kind == .habits)
        #expect(both.weeklyRows.map(\.id) == [id])
        #expect(try await locked())
        // Only the habit: still locked, now on the weekly variant.
        let vm = viewModel()
        vm.complete(readId)
        try await lockAwait("the tick to be stored") { try await habits.today().allDone }
        #expect(try await locked())
        #expect(try await ui().mode == .locked)
        #expect(try await ui().kind == .weekly)
        // The session too: open.
        vm.logWeekly(id)
        try await lockAwait("the session to be stored") { try await !entries().isEmpty }
        #expect(try await !locked())
        #expect(try await ui().mode == .open)
    }

    @Test func onlyTheSessionLoggedTheHabitStillHoldsTheLockAndTheRowCanBeUndone() async throws {
        let id = try await goal()
        _ = try await habits.undo(readId)
        let vm = viewModel()
        vm.logWeekly(id)
        try await lockAwait("the session to be stored") { try await !entries().isEmpty }
        #expect(try await locked())
        #expect(try await ui().weeklyRows.map(\.id) == [id])
        #expect(try await ui().weeklyRows.first?.week.doneToday == true)
        vm.undoWeekly(id)
        try await lockAwait("the undo to be stored") { try await entries().isEmpty }
        #expect(try await lock.currentState().weeklyMustDoIncomplete)
    }

    @Test func aTickThatFinishesTheHabitsWhileASessionIsLeftFinishesNothingAndTheSessionLeavesTheMomentForKept() async throws {
        let goalId = try await goal()
        _ = try await habits.undo(readId)
        let vm = viewModel()
        // The screen is up and showing the habit and the session, as the Locked screen keeps it.
        let watching = Task { await vm.run() }
        defer { watching.cancel() }
        try await lockAwait("the lock screen's state") { vm.state.loaded && vm.state.remaining == 1 && vm.state.weeklyMustDo.count == 1 }
        vm.complete(readId)
        try await lockAwait("the tick to be stored") { try await habits.today().allDone }
        try await lockAwait("the screen to follow the tick") { vm.state.remaining == 0 }
        #expect(!(vm.moment || vm.finishing), "the screen is still locked, so the moment does not go up")
        #expect(try await prefs.currentSettings().celebrationShownDate == nil, "not claimed: it has not played")
        // The session is the other half of today's promise (story #176): the day is not finished yet.
        #expect(try await prefs.currentSettings().celebrationPendingDate == nil, "nothing pending for KEPT yet")
        #expect(analytics.count("day_completed") == 0)

        // The session, logged from its row on this screen, finishes the day; the moment waits for KEPT.
        vm.logWeekly(goalId)
        try await lockAwait("the session to be stored") { try await prefs.currentSettings().celebrationPendingDate != nil }
        #expect(try await prefs.currentSettings().celebrationPendingDate == "2026-11-25")
        #expect(try await prefs.currentSettings().celebrationShownDate == nil, "still not played here")
        #expect(analytics.count("day_completed") == 1, "finished once, by whichever came last")
        #expect(analytics.count("screen:\(Screens.celebration)") == 0)
    }

    // MARK: breaks and night lockdown

    @Test func aBreakOnAWeeklyLockPausesItCostsWhatABreakCostsAndLogsNoSession() async throws {
        _ = try await goal()
        var raised = try await sprig.current()
        raised.level = 5
        try await sprig.write(raised)
        #expect(try await locked())
        let taken = try await lock.breakLock()
        #expect(taken.unlockedUntil - taken.timestamp == 30 * 60_000)
        #expect(try await !locked(), "paused")
        #expect(try await entries() == [])
        #expect(try await lock.currentState().weeklyMustDoIncomplete, "still a must-do day")
        #expect(try await lock.currentState().breaksUsedThisWeek == 1)
        #expect(try await sprig.current().level == 4)
        #expect(try await sprig.current().wilted)
        #expect(try await deps.graph.database.dayRecordDao().get("2026-11-25")?.breaksUsed == 1)
        // The break runs out: the session is still owed, so the lock is back.
        try await at("2026-11-25", "09:31")
        #expect(try await locked())
    }

    @Test func nightLockdownShowsItsOwnScreenWhileItsWindowIsOpenThenTheWeeklyLockShows() async throws {
        _ = try await goal()
        // Daily window from 6:00 am, night lockdown until 7:00 am: they overlap for an hour.
        try await prefs.updateSettings { var s = $0; s.lockFromMinute = 6 * 60; s.nightLockEnabled = true; return s }
        try await at("2026-11-25", "06:30")
        #expect(try await reason() == .night)
        #expect(try await ui().kind == .night)
        #expect(try await ui().weekly == nil)
        try await at("2026-11-25", "07:00")
        #expect(try await reason() == .daily)
        #expect(try await ui().kind == .weekly)
    }
}
