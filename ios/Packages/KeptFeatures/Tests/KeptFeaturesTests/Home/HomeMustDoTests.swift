// Port of feature/home/HomeMustDoTest.kt.

import KeptCore
import KeptData
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// Home agrees with the lock on a must-do day (planner's items on #175, from QA on #174): the
/// headline does not say "Promise kept. Apps are open." while a weekly goal's session holds the
/// lock, and after the give-up time the card stops promising a lock. And with the streak
/// (story #176): a must-do day whose session was not logged before the give-up time is not a
/// kept promise, on the headline, on Sprig, or on today's dot in the last seven days.
///
/// Each check reads what Home hands the views that draw it: the headline and its line, the
/// card's status, what VoiceOver hears for Sprig and for each day of the week row.
@MainActor
struct HomeMustDoTests {
    private func plain(_ text: String) -> String { text.replacing(String(WeeklyCardCopy.nbsp), with: " ") }

    private func headline(_ s: HomeUiState) -> String { plain(s.headline) }

    private func line(_ s: HomeUiState) -> String { plain(s.line) }

    /// The card's status line.
    private func status(_ s: HomeUiState) -> String { weeklyCard(s.weeklyGoals[0], lockEndedToday: s.pastDue).status.line }

    private func sprigSays(_ s: HomeUiState) -> String { SprigLook.contentDescription(form: s.form, pose: s.sprigPose, wilted: s.sprig.wilted) }

    /// What VoiceOver hears for the seven days of the week row.
    private func week(_ s: HomeUiState) -> [String] { s.weekDots.map { weekDaySpoken(date: $0.0, dot: $0.1) } }

    @Test func habitsDoneAndTheMustDoSessionNotLoggedReadsOneToGo() {
        let waiting = HomeFixtures.state(total: 2, done: 2, weekly: [HomeFixtures.todayCounts()])
        #expect(headline(waiting) == "One to go.")
        #expect(line(waiting) == "Apps unlock when you finish, or at 9:00 pm.")
        #expect(status(waiting) == "Today counts: apps lock until it's done")
        // The day is not finished, so the sky and Sprig do not celebrate it.
        let cheering = sprigSays(waiting)
        let finished = HomeFixtures.state(total: 2, done: 2)
        #expect(headline(finished) == "Promise kept.")
        #expect(cheering != sprigSays(finished), "Sprig reads the same waiting on a session ('\(cheering)') as on a finished day")
    }

    @Test func aHabitAndAMustDoSessionLeftReadsTwoToGo() {
        #expect(headline(HomeFixtures.state(total: 2, done: 1, weekly: [HomeFixtures.todayCounts()])) == "Two to go.")
    }

    @Test func theTodayCountIsStillTheHabitsAlone() {
        let s = HomeFixtures.state(total: 2, done: 2, weekly: [HomeFixtures.todayCounts()])
        #expect(s.day.total == 3)
        #expect(s.today.total == 2)
        #expect(!s.day.keptOnTime)
        #expect(s.today.allDoneOnTime)
    }

    @Test func onceTheSessionIsLoggedOrOnAFreeDayHomeSaysPromiseKept() {
        let logged = HomeFixtures.state(total: 2, done: 2, weekly: [HomeFixtures.goal(1, "Exercise", 4, 3)])
        #expect(headline(logged) == "Promise kept.")
        #expect(line(logged) == "Apps are open. See you tomorrow.")
        let free = HomeFixtures.state(total: 2, done: 2, weekly: [HomeFixtures.onTrack()])
        #expect(headline(free) == "Promise kept.")
        #expect(status(free) == "On track, no lock")
    }

    @Test func afterTheGiveUpTimeASkippedMustDoDayIsNotAKeptPromise() {
        let kept = HomeFixtures.state(total: 2, done: 2, pastDue: true)
        #expect(headline(kept) == "Promise kept.")
        #expect(week(kept).contains("Wednesday, kept"))
        let cheering = sprigSays(kept)

        // The same evening with the must-do session never logged: the habits were not the whole promise.
        let skipped = HomeFixtures.state(total: 2, done: 2, pastDue: true, weekly: [HomeFixtures.todayCounts()])
        #expect(headline(skipped) == "Too late to count.")
        #expect(line(skipped) == "Apps are open. Today won't count.")
        #expect(status(skipped) == "Past the give-up time, no lock")
        #expect(week(skipped).contains("Wednesday, today"))
        #expect(!week(skipped).contains("Wednesday, kept"))
        #expect(cheering != sprigSays(skipped), "Sprig cheers a missed must-do day")
        // The habits were all in time, so the banner about ticking them late has nothing to say.
        #expect(!homeBanners(skipped).contains(.tooLate))
        #expect(!Tags.layout { HomeFrame(s: skipped) }.has("home_too_late"))

        // With a habit left as well, Home's own line and the same card line.
        let both = HomeFixtures.state(total: 2, done: 1, pastDue: true, weekly: [HomeFixtures.todayCounts()])
        #expect(headline(both) == "One to go.")
        #expect(line(both) == "Apps are open. Today won't count.")
        #expect(status(both) == "Past the give-up time, no lock")
    }

    @Test func aMustDoSessionLoggedInTimeKeepsTheDayAndOneLoggedLateDoesNot() {
        // Wednesday of example A with today's session logged: before the give-up time, then after it.
        let logged = HomeFixtures.goal(1, "Exercise", 4, 3)
        let inTime = HomeFixtures.state(total: 2, done: 2, pastDue: true, weekly: [logged])
        #expect(headline(inTime) == "Promise kept.")
        #expect(line(inTime) == "Apps are open. See you tomorrow.")
        #expect(week(inTime).contains("Wednesday, kept"))

        var lateSession = logged
        lateSession.loggedTodayAt = HomeFixtures.due
        let late = HomeFixtures.state(total: 2, done: 2, pastDue: true, weekly: [lateSession])
        #expect(headline(late) == "Too late to count.")
        #expect(line(late) == "Apps are open. Today won't count.")
        #expect(week(late).contains("Wednesday, today"))
    }

    @Test func todaysDotWaitsForTheMustDoSession() {
        // Before the give-up time, habits done and the session still to do: today is not gold yet.
        #expect(week(HomeFixtures.state(total: 2, done: 2, weekly: [HomeFixtures.todayCounts()])).contains("Wednesday, today"))
        #expect(week(HomeFixtures.state(total: 2, done: 2, weekly: [HomeFixtures.goal(1, "Exercise", 4, 3)])).contains("Wednesday, kept"))
    }

    @Test func aDayThatIsNotAMustDoDayIsKeptByTheHabitsAloneAfterTheGiveUpTime() {
        let s = HomeFixtures.state(total: 2, done: 2, pastDue: true, weekly: [HomeFixtures.onTrack()])
        #expect(headline(s) == "Promise kept.")
        #expect(status(s) == "On track, no lock")
    }

    // --- the "Promise kept" moment says "Apps are open.", so it waits for the session too ---

    @Test func theMomentInKeptWaitsUntilTheMustDoSessionIsLogged() async throws {
        let store = try TestStore(HomeFixtures.today, hour: 9)
        let deps = store.deps
        try await deps.prefs.updateSettings { settings in
            var done = settings
            done.onboardingDone = true
            return done
        }
        let goalId = try await deps.graph.database.weeklyGoalDao().insert(
            WeeklyGoalEntity(title: "Exercise", iconKey: "run", daysPerWeek: 4, createdAt: 0, effectiveFrom: "2026-11-01")
        )
        // The last habit is ticked on Home, in time. On a must-do day that is half the promise:
        // nothing is pending for KEPT until the session is logged too (story #176).
        let read = try await deps.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
        _ = try await deps.actions.complete(habitId: read)
        #expect(try await store.settings().celebrationPendingDate == nil)

        let vm = CelebrationViewModel(deps: deps)
        let watching = Task { await vm.run() }
        defer { watching.cancel() }
        // The view model has read the store once it shows a streak written after it started.
        try await deps.sprig.update { sprig in
            var three = sprig
            three.streakDays = 3
            return three
        }
        try await eventually("the view model follows the store") { vm.state.streakDays == 3 }
        #expect(!vm.state.due, "\"Apps are open.\" while the weekly session holds the lock")

        _ = try await deps.actions.logWeekly(goalId)
        #expect(try await store.settings().celebrationPendingDate == "2026-11-25")
        try await eventually("the session is logged: the moment plays") { vm.state.due }
    }
}
