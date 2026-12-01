import Foundation
import KeptCore
import Testing
@testable import KeptData

/// Port of `RolloverWeeklyStoreTest`. The rollover on a must-do day (issue #165, story #176): the
/// real `RolloverRunner` and repositories on an in-memory store, with a clock the test moves. What
/// is read back is what History, the recap and Home's last seven days read: `day_records`, and
/// the streak.
///
/// The week is Sunday 22 to Saturday 28 November 2026. One daily habit, "Read". The shield's week
/// is the ISO one, Monday 23 to Sunday 29 (`2026-W48`).
struct RolloverWeeklyStoreTests {
    /// The store as the Kotlin `setUp` leaves it, and the daily habit's id.
    private struct World {
        let store: TestStore
        let readId: Int

        var g: KeptGraph { store.graph }
        var recaps: [RolloverEngine.DaySummary] { store.recaps.summaries }

        func settled(lastRollover: String, shield: Bool, streak: Int = 5) async throws {
            let last = try #require(LocalDate.parse(lastRollover))
            try await g.prefs.updateSprig { _ in
                SprigState(level: 3, streakDays: streak, bestStreak: streak, shieldAvailable: shield, shieldWeekKey: "2026-W48", lastRolloverDate: last)
            }
        }

        /// The daily habit, ticked on `day` at `hhmm`.
        func read(_ day: String, _ hhmm: String = "09:00") async throws {
            store.goTo(day, hhmm)
            #expect(try await g.habits.markDone(habitId: readId) != nil)
        }

        /// A goal set on 1 November, so every day of these weeks counts in full.
        func goal(_ title: String = "Exercise", days: Int = 4, from: String = "2026-11-01") async throws -> Int {
            let dao = g.database.weeklyGoalDao()
            return try await dao.insert(
                WeeklyGoalEntity(title: title, iconKey: "run", daysPerWeek: days, createdAt: 0, effectiveFrom: from, sortOrder: try await dao.active().count)
            )
        }

        /// Today's session, logged on `day` at `hhmm` the way the app logs it: keyed by the local date.
        func session(_ goalId: Int, _ day: String, _ hhmm: String = "10:00") async throws {
            store.goTo(day, hhmm)
            #expect(g.time.todayKey() == day)
            let entry = WeeklyGoalEntryEntity(goalId: goalId, date: g.time.todayKey(), completedAt: g.time.nowMillis())
            #expect(try await g.database.weeklyGoalEntryDao().insertIfAbsent(entry) > 0)
        }

        /// Runs the rollover on `day` just after midnight.
        @discardableResult
        func rollOn(_ day: String, _ hhmm: String = "00:05") async throws -> [RolloverEngine.Output] {
            store.goTo(day, hhmm)
            return try await g.rollover.runPending()
        }

        func record(_ day: String) async throws -> DayRecordEntity { try #require(try await g.database.dayRecordDao().get(day)) }
        func streak() async throws -> Int { try await g.prefs.currentSprig().streakDays }
        func kept() -> [DataAnalyticsValue?] { store.analytics.properties(of: "rollover").map { $0["kept"] } }

        /// "kept", "shield" or "missed", with the weekly columns: what the day's row came to.
        func day(_ day: String) async throws -> String {
            let r = try await record(day)
            let what = r.countedForStreak ? "kept" : r.shieldConsumed ? "shield" : "missed"
            return "\(what) \(r.weeklyDone)/\(r.weeklyDue)" + (r.weeklyMissed.isEmpty ? "" : " \(r.weeklyMissed.replacingOccurrences(of: "\n", with: "+"))")
        }
    }

    private func world() async throws -> World {
        let store = try TestStore("2026-11-25", "08:00")
        try await store.graph.prefs.clearAll()
        try await store.graph.prefs.updateSettings { stored in
            var s = stored
            s.onboardingDone = true
            s.firstUseDate = LocalDate(2026, 11, 1)
            s.lockFromMinute = 7 * 60
            s.dueMinute = 21 * 60
            return s
        }
        let readId = try await store.graph.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
        let world = World(store: store, readId: readId)
        // Tuesday is closed: a five day streak, and this ISO week's shield already spent.
        try await world.settled(lastRollover: "2026-11-24", shield: false)
        return world
    }

    private func zone(_ id: String) throws -> TimeZone { try #require(TimeZone(identifier: id)) }

    // --- both outcomes, and the shield ---------------------------------------------------------

    @Test func aMustDoDayWithTheHabitAndTheSessionDoneInTimeIsKept() async throws {
        let w = try await world()
        let g = try await w.goal()
        try await w.read("2026-11-25")
        try await w.session(g, "2026-11-25")

        let out = try await w.rollOn("2026-11-26")

        #expect(out.count == 1)
        #expect(try await w.day("2026-11-25") == "kept 1/1")
        #expect(try await w.streak() == 6)
        #expect(try await w.record("2026-11-25").finalized)
        #expect(w.kept() == [.bool(true)])
        #expect(try w.recaps.single().countedForStreak)
    }

    @Test func aMustDoDayWithTheHabitDoneAndTheSessionSkippedIsMissedAndResetsTheStreak() async throws {
        let w = try await world()
        _ = try await w.goal()
        try await w.read("2026-11-25")

        try await w.rollOn("2026-11-26")

        let r = try await w.record("2026-11-25")
        #expect(try await w.day("2026-11-25") == "missed 0/1 Exercise")
        #expect(r.habitsDone == 1 && r.habitsTotal == 1, "the habit was done; only the session was not")
        #expect(r.streakEnd == 0)
        #expect(try await w.streak() == 0)
        #expect(w.kept() == [.bool(false)], "rollover.kept follows the streak")
        #expect(try w.recaps.single().streakReset)
    }

    @Test func theWeeklyShieldCoversASkippedMustDoDay() async throws {
        let w = try await world()
        try await w.settled(lastRollover: "2026-11-24", shield: true)
        _ = try await w.goal()
        try await w.read("2026-11-25")

        try await w.rollOn("2026-11-26")

        #expect(try await w.day("2026-11-25") == "shield 0/1 Exercise")
        #expect(try await w.streak() == 5)
        #expect(try await !w.g.prefs.currentSprig().shieldAvailable)
        #expect(w.kept() == [.bool(false)])
    }

    @Test func aDayThatIsNotAMustDoDayIgnoresTheGoalAndADayWithNoGoalIsAsBefore() async throws {
        let w = try await world()
        // Tuesday rolled, Wednesday with no goal at all.
        try await w.read("2026-11-25")
        try await w.rollOn("2026-11-26")
        #expect(try await w.day("2026-11-25") == "kept 0/0")
        // A goal of 2 a week, nothing logged: Thursday has 3 days left, so it is free.
        _ = try await w.goal(days: 2)
        try await w.read("2026-11-26")
        try await w.rollOn("2026-11-27")
        #expect(try await w.day("2026-11-26") == "kept 0/0")
        #expect(try await w.streak() == 7)
    }

    // --- the day is judged as it was, whenever the rollover runs --------------------------------

    @Test func aCatchUpOverFourDaysAndASundayJudgesEachDayInItsOwnWeek() async throws {
        let w = try await world()
        // 2 a week, nothing logged by Thursday. Thursday is closed; then no rollover runs until Tuesday.
        try await w.settled(lastRollover: "2026-11-26", shield: false)
        let g = try await w.goal(days: 2)
        // Friday: 2 days left, 2 needed. Habit and session done.
        try await w.read("2026-11-27")
        try await w.session(g, "2026-11-27")
        // Saturday: 1 day left, 1 needed. The habit is done, the session is not.
        try await w.read("2026-11-28")
        // Sunday: a new week, 7 days for 2. Habit done, no session, nothing due.
        try await w.read("2026-11-29")
        // Monday: a session, though none was due.
        try await w.read("2026-11-30")
        try await w.session(g, "2026-11-30")

        // Tuesday morning: this week stands at 1 of 2 with 5 days left, which says nothing about last week.
        let out = try await w.rollOn("2026-12-01", "08:00")

        #expect(out.count == 4)
        #expect(try await w.day("2026-11-27") == "kept 1/1")
        #expect(try await w.day("2026-11-28") == "missed 0/1 Exercise")
        #expect(try await w.day("2026-11-29") == "kept 0/0")
        #expect(try await w.day("2026-11-30") == "kept 0/0")
        var streakEnds: [Int] = []
        for day in ["2026-11-27", "2026-11-28", "2026-11-29", "2026-11-30"] { streakEnds.append(try await w.record(day).streakEnd) }
        #expect(streakEnds == [6, 0, 1, 2])
        #expect(w.kept() == [.bool(true), .bool(false), .bool(true), .bool(true)])
        #expect(try w.recaps.single().date == LocalDate(2026, 11, 28), "the recap is about the day the streak was lost")
        #expect(try w.recaps.single().weeklyMissed == ["Exercise"])
    }

    @Test func daysThePhoneWasOffAreMissedWithTheirMustDoSessionsRecorded() async throws {
        let w = try await world()
        // Example A's week, and the phone off from Wednesday: nothing ticked, nothing logged.
        _ = try await w.goal()
        try await w.rollOn("2026-11-28", "08:00")
        // Wednesday to Friday each needed a session: 4 in 4 days, then one the week could no longer make up.
        var days: [String] = []
        for day in ["2026-11-25", "2026-11-26", "2026-11-27"] { days.append(try await w.day(day)) }
        #expect(days == ["missed 0/1 Exercise", "missed 0/1 Exercise", "missed 0/1 Exercise"])
        #expect(try await w.record("2026-11-25").habitsDone == 0)
    }

    @Test func runningTheRolloverAgainChangesNothing() async throws {
        let w = try await world()
        _ = try await w.goal()
        try await w.read("2026-11-25")
        try await w.rollOn("2026-11-26")
        let first = try await w.record("2026-11-25")
        let state = try await w.g.prefs.currentSprig()

        // Again at once, and again later the same day after the session is logged a day late.
        #expect(try await w.g.rollover.runPending() == [])
        _ = try await w.g.database.weeklyGoalEntryDao().insertIfAbsent(WeeklyGoalEntryEntity(goalId: 1, date: "2026-11-26", completedAt: w.g.time.nowMillis()))
        #expect(try await w.rollOn("2026-11-26", "18:00") == [])

        #expect(try await w.record("2026-11-25") == first)
        #expect(try await w.g.prefs.currentSprig() == state)
        #expect(w.kept().count == 1)
        #expect(w.recaps.count == 1)
    }

    @Test func withNoDailyHabitAMustDoSessionAloneDoesNotMakeTheDayCount() async throws {
        let w = try await world()
        try await w.g.database.habitDao().deactivate(w.readId)
        let g = try await w.goal()
        try await w.session(g, "2026-11-25")

        try await w.rollOn("2026-11-26")

        let r = try await w.record("2026-11-25")
        #expect(try await w.day("2026-11-25") == "missed 1/1")
        #expect(r.habitsTotal == 0)
        #expect(w.kept() == [.bool(false)])
    }

    // --- goals changed between the give-up time and the rollover ----------------------------------------

    @Test func theRolloverReadsTheGoalsAsTheyAreWhenItRuns() async throws {
        let w = try await world()
        // Wednesday's session is skipped on two goals and the shield is there to be spent. At 9:10 pm, past
        // the give-up time, the lock has ended and an edit asks nothing: one goal is deleted, the other lowered to 2.
        try await w.settled(lastRollover: "2026-11-24", shield: true)
        let gone = try await w.goal("Exercise", days: 4)
        let lowered = try await w.goal("Read Dune", days: 4)
        try await w.read("2026-11-25")
        w.store.goTo("2026-11-25", "21:10")
        try await w.g.database.weeklyGoalDao().deactivate(gone)
        #expect(try await w.g.database.weeklyGoalDao().updateActive(id: lowered, title: "Read Dune", iconKey: "book", daysPerWeek: 2, targetValue: nil, unit: nil) == 1)

        try await w.rollOn("2026-11-26")

        // Nothing stores what a goal asked on a past day, so neither is held against Wednesday: the
        // day is recorded kept, the streak grows and the shield is not spent (DECISIONS.md, #176).
        #expect(try await w.day("2026-11-25") == "kept 0/0")
        #expect(try await w.streak() == 6)
        #expect(try await w.g.prefs.currentSprig().shieldAvailable)
    }

    // --- local dates, not elapsed hours --------------------------------------------------------

    @Test func a23HourDayIsStillOneDayWithTheGiveUpTimeAt9PmLocal() async throws {
        let w = try await world()
        // New York, Sunday 8 March 2026: clocks go forward at 2 am. 7 a week, so every day is a must-do day.
        w.store.clock.zone = try zone("America/New_York")
        try await w.g.prefs.updateSprig { stored in
            var s = stored
            s.lastRolloverDate = LocalDate(2026, 3, 7)
            s.shieldWeekKey = "2026-W10"
            s.shieldAvailable = false
            return s
        }
        let g = try await w.goal(days: 7, from: "2026-02-01")
        try await w.read("2026-03-08")
        try await w.session(g, "2026-03-08", "20:30")
        try await w.read("2026-03-09")
        try await w.session(g, "2026-03-09", "21:30")

        try await w.rollOn("2026-03-10")

        #expect(try await w.day("2026-03-08") == "kept 1/1")
        // Monday starts a new ISO week, so the refilled shield takes the late session's day.
        #expect(try await w.day("2026-03-09") == "shield 0/1 Exercise")
    }

    @Test func aSessionStaysOnTheDateItWasLoggedForAfterAZoneChange() async throws {
        let w = try await world()
        // Logged at noon on Wednesday in New York; the rollover runs on Thursday in Los Angeles.
        w.store.clock.zone = try zone("America/New_York")
        let g = try await w.goal()
        try await w.read("2026-11-25", "11:00")
        try await w.session(g, "2026-11-25", "12:00")
        w.store.clock.zone = try zone("America/Los_Angeles")

        try await w.rollOn("2026-11-26", "06:00")

        #expect(try await w.day("2026-11-25") == "kept 1/1")
        #expect(try await w.g.database.weeklyGoalEntryDao().between(from: "2026-11-01", to: "2026-12-31").map(\.date) == ["2026-11-25"])
    }
}
