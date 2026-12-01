import Foundation
import GRDB
import KeptCore
import os
import Testing
@testable import KeptData

/// Port of `WeeklyGoalRepositoryTest`. Weekly goals over a real in-memory store (issue #165, story
/// #172): one session a day however often it is logged, undo, the limit of three, and progress
/// counted from the entries.
struct WeeklyGoalRepositoryTests {
    private let store: TestStore
    private var goals: WeeklyGoalRepository { store.graph.weeklyGoals }
    private var db: KeptDatabase { store.graph.database }
    private var time: TimeSource { store.graph.time }

    /// Wednesday 25 November 2026, noon, UTC. The week is Sunday 22 to Saturday 28.
    init() throws {
        store = try TestStore("2026-11-25", "12:00")
    }

    /// Moves the clock to `day` at `hhmm`, UTC, whatever zone the phone is in.
    private func moveTo(_ day: String, _ hhmm: String) { store.clock.now = at(day, hhmm) }

    private func zone(_ id: String) throws -> TimeZone { try #require(TimeZone(identifier: id)) }

    private func entryRows() async throws -> [String] {
        try await db.weeklyGoalEntryDao().between(from: "0000-01-01", to: "9999-12-31").sorted { $0.date < $1.date }.map { "\($0.goalId) \($0.date)" }
    }

    private func week(_ id: Int) async throws -> WeeklyGoalRules.Week {
        try await goals.thisWeek().filter { $0.id == id }.single().week
    }

    /// A goal's target as the Kotlin tests' `targetValue to unit`.
    private struct Target: Equatable {
        var value: Int?
        var unit: String?

        init(_ value: Int?, _ unit: String?) {
            self.value = value
            self.unit = unit
        }
    }

    private func target(_ id: Int) async throws -> Target {
        let goal = try #require(try await db.weeklyGoalDao().byId(id))
        return Target(goal.targetValue, goal.unit)
    }

    // --- add, edit, remove ---------------------------------------------------------------------

    @Test func aNewGoalCountsFromTodayAndTakesItsIconFromTheName() async throws {
        let id = try #require(try await goals.addGoal(title: "  Exercise ", daysPerWeek: 4))
        let goal = try #require(await goals.observeGoals().first()).single()
        #expect(goal.id == id)
        #expect(goal.title == "Exercise")
        #expect(goal.iconKey == "run")
        #expect(goal.daysPerWeek == 4)
        #expect(goal.isActive)
        #expect(goal.effectiveFrom == "2026-11-25")
        #expect(goal.createdAt == store.clock.now.toEpochMilli())
        // Created on a Wednesday: the first week asks for 3, and the creation day is not must-do.
        let w = try await week(id)
        #expect(w.target == 3)
        #expect(!w.isMustDay)
    }

    @Test func twoSavesAtTwoGoalsAddOnlyOne() async throws {
        for n in 1...2 { _ = try await goals.addGoal(title: "Goal \(n)", daysPerWeek: 3) }
        async let first = goals.addGoal(title: "Late 1", daysPerWeek: 3)
        async let second = goals.addGoal(title: "Late 2", daysPerWeek: 3)
        let results = try await [first, second]
        #expect(results.filter { $0 != nil }.count == 1)
        #expect(try await db.weeklyGoalDao().active().count == 3)
    }

    @Test func aRemovedGoalMakesRoomAgainAndKeepsItsSessions() async throws {
        var ids: [Int] = []
        for n in 1...3 { ids.append(try #require(try await goals.addGoal(title: "Goal \(n)", daysPerWeek: 3))) }
        _ = try await goals.logToday(ids[0])
        #expect(try await goals.addGoal(title: "Goal 4", daysPerWeek: 3) == nil)
        try await goals.removeGoal(ids[0])
        #expect(try await goals.thisWeek().map(\.id) == Array(ids.dropFirst()))
        #expect(try await goals.addGoal(title: "Goal 4", daysPerWeek: 3) != nil)
        #expect(try await entryRows() == ["\(ids[0]) 2026-11-25"])
        #expect(try await !goals.logToday(ids[0]), "a removed goal takes no session")
    }

    @Test func weeklyGoalsAndDailyHabitsHaveSeparateLimits() async throws {
        let habits = store.graph.habits
        for n in 0..<HabitLimits.maxHabits {
            #expect(try await habits.addHabitWithinLimit(title: "Habit \(n)", iconKey: "write", proofType: .manual, targetValue: 1, unit: "times") != nil)
        }
        for n in 0..<WeeklyGoalRules.maxGoals { #expect(try await goals.addGoal(title: "Goal \(n)", daysPerWeek: 3) != nil) }
        #expect(try await db.habitDao().active().count == HabitLimits.maxHabits)
        #expect(try await habits.addHabitWithinLimit(title: "One more", iconKey: "write", proofType: .manual, targetValue: 1, unit: "times") == nil)
        #expect(try await goals.addGoal(title: "One more", daysPerWeek: 3) == nil)
    }

    @Test func aBlankOrTooLongNameOrDaysOutside1To7IsNotSaved() async throws {
        await #expect(throws: IllegalArgumentError.self) { try await goals.addGoal(title: "   ", daysPerWeek: 3) }
        await #expect(throws: IllegalArgumentError.self) { try await goals.addGoal(title: String(repeating: "x", count: 29), daysPerWeek: 3) }
        await #expect(throws: IllegalArgumentError.self) { try await goals.addGoal(title: "Read", daysPerWeek: 0) }
        await #expect(throws: IllegalArgumentError.self) { try await goals.addGoal(title: "Read", daysPerWeek: 8) }
        #expect(try await db.weeklyGoalDao().active().count == 0)
        #expect(try await goals.addGoal(title: String(repeating: "x", count: 28), daysPerWeek: 7) != nil)
    }

    @Test func editingTheTargetMidWeekAppliesNowAndKeepsLoggedSessions() async throws {
        moveTo("2026-11-16", "12:00")  // set the week before, so this week has the full target
        let id = try #require(try await goals.addGoal(title: "Exercise", daysPerWeek: 4))
        moveTo("2026-11-23", "12:00")  // Monday
        #expect(try await goals.logToday(id))
        moveTo("2026-11-26", "12:00")  // Thursday
        let before = try await week(id)
        #expect(before.needed == 3)
        #expect(before.isMustDay)

        #expect(try await goals.updateGoal(id: id, title: "Read", daysPerWeek: 2, targetValue: nil, unit: nil))

        let after = try await week(id)
        #expect(after.target == 2)
        #expect(after.done == 1)
        #expect(after.needed == 1)
        #expect(after.remaining == 3)
        #expect(!after.isMustDay)
        let goal = try #require(try await db.weeklyGoalDao().byId(id))
        #expect(goal.title == "Read")
        #expect(goal.iconKey == "book")
        #expect(goal.effectiveFrom == "2026-11-16", "the start date does not move")
        #expect(try await !goals.updateGoal(id: id + 99, title: "Read", daysPerWeek: 2, targetValue: nil, unit: nil))
    }

    // --- the target (story #205, task #206) ----------------------------------------------------

    @Test func addAndUpdateStoreTheTargetAndAGoalCanHaveNone() async throws {
        let id = try #require(try await goals.addGoal(title: "Exercise", daysPerWeek: 4, targetValue: 30, unit: "min"))
        #expect(try await target(id) == Target(30, "min"))
        #expect(try await goals.updateGoal(id: id, title: "Exercise", daysPerWeek: 4, targetValue: 45, unit: "min"))
        #expect(try await target(id) == Target(45, "min"))
        let bare = try #require(try await goals.addGoal(title: "Tidy room", daysPerWeek: 2))
        #expect(try await target(bare) == Target(nil, nil), "no target")
        #expect(try await goals.updateGoal(id: bare, title: "Tidy room", daysPerWeek: 2, targetValue: 1, unit: "times"), "editing can add one")
        #expect(try await target(bare) == Target(1, "times"))
        // A target changes nothing about the week: one tap logs one session.
        #expect(try await goals.logToday(id))
        #expect(try await week(id).done == 1)
    }

    @Test func anInvalidTargetIsRejected() async throws {
        for (v, u) in [(0, "min"), (1000, "min"), (30, " "), (30, nil), (nil, "min")] as [(Int?, String?)] {
            await #expect(throws: IllegalArgumentError.self, "\(String(describing: v)) \(String(describing: u))") {
                try await goals.addGoal(title: "Exercise", daysPerWeek: 4, targetValue: v, unit: u)
            }
        }
        let id = try #require(try await goals.addGoal(title: "Exercise", daysPerWeek: 4, targetValue: 999, unit: "pages"))
        await #expect(throws: IllegalArgumentError.self) {
            try await goals.updateGoal(id: id, title: "Exercise", daysPerWeek: 4, targetValue: 0, unit: "min")
        }
        #expect(try #require(try await db.weeklyGoalDao().byId(id)).targetValue == 999)
    }

    @Test func updatingARemovedGoalWithATargetStillDoesNothing() async throws {
        let id = try #require(try await goals.addGoal(title: "Exercise", daysPerWeek: 4, targetValue: 30, unit: "min"))
        try await goals.removeGoal(id)
        #expect(try await !goals.updateGoal(id: id, title: "Exercise", daysPerWeek: 4, targetValue: 45, unit: "min"))
        #expect(try #require(try await db.weeklyGoalDao().byId(id)).targetValue == 30)
    }

    // --- an edit racing a remove (review on #177, closed in #173) --------------------------------

    /// Android wraps its `WeeklyGoalDao` in a fake that removes the goal the moment anything reads
    /// it: the gap an edit that reads the row and then writes it back whole leaves open for a
    /// remove. The data access objects here are structs over the store, so there is nothing to
    /// wrap. What that test protects is asserted on the store itself instead: every statement the
    /// edit runs is watched, and it must read nothing of `weekly_goals` and write it with the one
    /// UPDATE that asks for an active goal, so there is no gap, and a goal removed first stays
    /// removed with what it was.
    @Test func anEditThatLosesToARemoveDoesNotBringTheGoalBack() async throws {
        let id = try #require(try await goals.addGoal(title: "Exercise", daysPerWeek: 4))
        let kept = try #require(try await goals.addGoal(title: "Study", daysPerWeek: 3))

        // The in-memory store has one connection, so this sees everything the edit does.
        let statements = OSAllocatedUnfairLock<[String]>(initialState: [])
        try await db.writer.write { db in
            db.trace(options: .statement) { event in
                guard case let .statement(statement) = event else { return }
                let sql = statement.sql
                statements.withLock { $0.append(sql) }
            }
        }
        // The remove wins: the edit that follows changes nothing.
        try await goals.removeGoal(id)
        statements.withLock { $0 = [] }
        let lost = try await goals.updateGoal(id: id, title: "Read", daysPerWeek: 2, targetValue: nil, unit: nil)
        let lostStatements = statements.withLock { $0 }
        // With no remove in the way, the same edit goes through.
        statements.withLock { $0 = [] }
        let edited = try await goals.updateGoal(id: kept, title: "Read", daysPerWeek: 2, targetValue: nil, unit: nil)
        let editedStatements = statements.withLock { $0 }
        try await db.writer.write { $0.trace(options: .statement, nil) }

        for run in [lostStatements, editedStatements] {
            let touching = run.filter { $0.contains("weekly_goals") }
            // The edit is one statement and read nothing, so there was no gap to remove in.
            #expect(touching.count == 1, "\(run)")
            #expect(touching.allSatisfy { $0.hasPrefix("UPDATE weekly_goals SET") && $0.hasSuffix("WHERE id = ? AND isActive = 1") }, "\(touching)")
            #expect(!touching.contains { $0.contains("isActive = ?") || $0.contains("isActive=") }, "isActive is never written by an edit: \(touching)")
        }

        #expect(!lost)
        let row = try #require(try await db.weeklyGoalDao().byId(id))
        #expect(!row.isActive, "the removed goal is active again")
        #expect(row.title == "Exercise" && row.daysPerWeek == 4)
        #expect(try #require(await goals.observeGoals().first()).map(\.id) == [kept])
        #expect(edited)
        #expect(try #require(try await db.weeklyGoalDao().byId(kept)).title == "Read")
    }

    @Test func editingARemovedGoalChangesNothingAndCannotPassTheLimit() async throws {
        let first = try #require(try await goals.addGoal(title: "Exercise", daysPerWeek: 4))
        try await goals.removeGoal(first)
        for n in 0..<WeeklyGoalRules.maxGoals { _ = try await goals.addGoal(title: "Goal \(n)", daysPerWeek: 3) }
        #expect(try await !goals.updateGoal(id: first, title: "Read", daysPerWeek: 2, targetValue: nil, unit: nil))
        let row = try #require(try await db.weeklyGoalDao().byId(first))
        #expect(!row.isActive)
        #expect(row.title == "Exercise", "a removed goal keeps what it was")
        #expect(row.daysPerWeek == 4)
        #expect(try await db.weeklyGoalDao().active().count == WeeklyGoalRules.maxGoals)
    }

    @Test func editsAndRemovesAtOnceNeverLeaveARemovedGoalActiveOrAFourthGoal() async throws {
        for n in 0..<2 { _ = try await goals.addGoal(title: "Keep \(n)", daysPerWeek: 3) }
        for round in 0..<40 {
            let id = try #require(try await goals.addGoal(title: "Round \(round)", daysPerWeek: 3))
            async let edit = goals.updateGoal(id: id, title: "Edited \(round)", daysPerWeek: 5, targetValue: nil, unit: nil)
            async let remove: Void = goals.removeGoal(id)
            _ = try await (edit, remove)
            #expect(try #require(try await db.weeklyGoalDao().byId(id)).isActive == false, "round \(round): the removed goal is active")
            #expect(try await db.weeklyGoalDao().active().count == 2, "round \(round)")
        }
    }

    @Test func anEditKeepsEverythingButTheActivityItsIconAndTheDays() async throws {
        let a = try #require(try await goals.addGoal(title: "Exercise", daysPerWeek: 4))
        let b = try #require(try await goals.addGoal(title: "Study", daysPerWeek: 2))
        var expected = try #require(try await db.weeklyGoalDao().byId(b))
        #expect(try await goals.updateGoal(id: b, title: "  Tidy room ", daysPerWeek: 6, targetValue: nil, unit: nil))
        expected.title = "Tidy room"
        expected.iconKey = "tidy"
        expected.daysPerWeek = 6
        #expect(try await db.weeklyGoalDao().byId(b) == expected)
        #expect(try #require(try await db.weeklyGoalDao().byId(a)).title == "Exercise", "the other goal is untouched")
    }

    // --- sessions ------------------------------------------------------------------------------

    @Test func loggingTodayTwiceStoresOneRowAndUndoRemovesIt() async throws {
        let id = try #require(try await goals.addGoal(title: "Exercise", daysPerWeek: 4))
        #expect(try await week(id).done == 0)

        #expect(try await goals.logToday(id))
        #expect(try await !goals.logToday(id), "the second tap stores nothing")

        #expect(try await entryRows() == ["\(id) 2026-11-25"])
        #expect(try await week(id).done == 1)
        #expect(try await week(id).doneToday)

        #expect(try await goals.undoToday(id))
        #expect(try await entryRows() == [])
        #expect(try await week(id).done == 0)
        #expect(try await !week(id).doneToday)
        #expect(try await !goals.undoToday(id), "nothing left to undo")
    }

    @Test func eachGoalHasItsOwnSessionAndANewDayTakesAnother() async throws {
        let a = try #require(try await goals.addGoal(title: "Exercise", daysPerWeek: 4))
        let b = try #require(try await goals.addGoal(title: "Read", daysPerWeek: 2))
        _ = try await goals.logToday(a)
        #expect(try await week(a).done == 1)
        #expect(try await week(b).done == 0)
        moveTo("2026-11-26", "12:00")
        #expect(try await goals.logToday(a))
        #expect(try await goals.logToday(b))
        #expect(try await week(a).done == 2)
        #expect(try await week(b).done == 1)
        #expect(try await entryRows() == ["\(a) 2026-11-25", "\(a) 2026-11-26", "\(b) 2026-11-26"])
    }

    @Test func undoOnlyTouchesToday() async throws {
        let id = try #require(try await goals.addGoal(title: "Exercise", daysPerWeek: 4))
        _ = try await goals.logToday(id)
        moveTo("2026-11-26", "12:00")
        #expect(try await !goals.undoToday(id))
        #expect(try await entryRows() == ["\(id) 2026-11-25"])
    }

    @Test func theCountResetsOnSundayAndTheOldSessionsStayStored() async throws {
        moveTo("2026-11-16", "12:00")
        let id = try #require(try await goals.addGoal(title: "Exercise", daysPerWeek: 4))
        moveTo("2026-11-25", "12:00")
        _ = try await goals.logToday(id)
        moveTo("2026-11-28", "23:59")  // Saturday night
        #expect(try await week(id).done == 1)
        moveTo("2026-11-29", "00:00")  // Sunday
        let w = try await week(id)
        #expect(w.weekStart == LocalDate(2026, 11, 29))
        #expect(w.done == 0)
        #expect(w.needed == 4)
        #expect(w.remaining == 7)
        #expect(!w.isMustDay)
        #expect(try await entryRows() == ["\(id) 2026-11-25"])
    }

    @Test func observeThisWeekFollowsASessionAndAnUndo() async throws {
        let id = try #require(try await goals.addGoal(title: "Exercise", daysPerWeek: 4))
        #expect(try #require(await goals.observeThisWeek().first()).single().week.done == 0)
        _ = try await goals.logToday(id)
        let logged = try #require(await goals.observeThisWeek().first()).single()
        #expect(logged.goal.id == id)
        #expect(logged.week.done == 1)
        _ = try await goals.undoToday(id)
        #expect(try #require(await goals.observeThisWeek().first()).single().week.done == 0)
        try await goals.removeGoal(id)
        #expect(try #require(await goals.observeThisWeek().first()) == [])
    }

    // --- dates ---------------------------------------------------------------------------------

    /// Saturday 21 November, 6:30 pm in Los Angeles is already Sunday 22 in London. The session is
    /// stored under the local date it was logged on and stays there after the phone changes zone.
    @Test func aZoneChangeMovesTodayButNotALoggedSession() async throws {
        store.clock.zone = try zone("America/Los_Angeles")
        moveTo("2026-11-09", "20:00")
        let id = try #require(try await goals.addGoal(title: "Exercise", daysPerWeek: 4))
        moveTo("2026-11-22", "02:30")
        #expect(time.today() == LocalDate(2026, 11, 21))
        _ = try await goals.logToday(id)
        let la = try await week(id)
        #expect(la.weekStart == LocalDate(2026, 11, 15))
        #expect(la.remaining == 1)
        #expect(la.done == 1)
        #expect(la.doneToday)

        store.clock.zone = try zone("Europe/London")  // the same instant, read in the new zone
        #expect(time.today() == LocalDate(2026, 11, 22))
        let london = try await week(id)
        #expect(london.weekStart == LocalDate(2026, 11, 22))
        #expect(london.remaining == 7)
        #expect(london.done == 0, "Saturday's session belongs to last week")
        #expect(!london.doneToday)
        #expect(try await entryRows() == ["\(id) 2026-11-21"])
        // Today in the new zone takes its own session.
        #expect(try await goals.logToday(id))
        #expect(try await entryRows() == ["\(id) 2026-11-21", "\(id) 2026-11-22"])
    }

    /// The 23-hour Sunday of 8 March 2026 in New York: one session on it, and Monday is the next day.
    @Test func theDstStartDayTakesOneSessionLikeAnyOther() async throws {
        store.clock.zone = try zone("America/New_York")
        moveTo("2026-03-02", "17:00")
        let id = try #require(try await goals.addGoal(title: "Exercise", daysPerWeek: 7))
        moveTo("2026-03-08", "06:30")  // 1:30 am, before the clocks jump
        #expect(try await week(id).isMustDay)
        #expect(try await week(id).remaining == 7)
        #expect(try await goals.logToday(id))
        moveTo("2026-03-08", "07:30")  // 3:30 am, after
        #expect(try await !goals.logToday(id))
        #expect(try await week(id).remaining == 7)
        moveTo("2026-03-09", "03:59")  // 11:59 pm Sunday, 23 hours after midnight
        #expect(try await week(id).remaining == 7)
        moveTo("2026-03-09", "04:00")  // Monday
        #expect(try await week(id).remaining == 6)
        #expect(try await week(id).isMustDay)
    }
}
