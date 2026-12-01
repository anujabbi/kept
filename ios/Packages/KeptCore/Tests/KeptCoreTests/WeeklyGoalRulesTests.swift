import Foundation
import Testing
@testable import KeptCore

/// Port of `WeeklyGoalRulesTest.kt`. Weekly goals (issue #165, story #172): the worked examples A to
/// D, target 7, the first partial week, a mid-week edit, and the date edge cases. The week used is
/// Sunday 22 to Saturday 28 November 2026.
struct WeeklyGoalRulesTests {
    private typealias DayState = WeeklyGoalRules.DayState
    private typealias Goal = WeeklyGoalRules.Goal

    private let sun = LocalDate.parse("2026-11-22")!
    private var mon: LocalDate { sun.plusDays(1) }
    private var tue: LocalDate { sun.plusDays(2) }
    private var wed: LocalDate { sun.plusDays(3) }
    private var thu: LocalDate { sun.plusDays(4) }
    private var fri: LocalDate { sun.plusDays(5) }
    private var sat: LocalDate { sun.plusDays(6) }
    private var nextSun: LocalDate { sun.plusDays(7) }
    private var week: [LocalDate] { [sun, mon, tue, wed, thu, fri, sat] }

    /// A goal that started counting weeks ago.
    private func goal(_ days: Int) -> WeeklyGoalRules.Goal {
        WeeklyGoalRules.Goal(daysPerWeek: days, effectiveFrom: LocalDate.parse("2026-11-01")!)
    }

    private func state(_ goal: WeeklyGoalRules.Goal, _ today: LocalDate, logged: [LocalDate]) -> WeeklyGoalRules.Week {
        WeeklyGoalRules.week(goal: goal, sessionDates: Set(logged), today: today)
    }

    private func state(_ goal: WeeklyGoalRules.Goal, _ today: LocalDate, _ logged: LocalDate...) -> WeeklyGoalRules.Week {
        state(goal, today, logged: logged)
    }

    // --- the week ------------------------------------------------------------------------------

    @Test func weekStartIsThePreviousOrSameSunday() {
        #expect(sun.dayOfWeek == .sunday)
        for day in week { #expect(WeeklyGoalRules.weekStart(day) == sun) }
        #expect(WeeklyGoalRules.weekStart(nextSun) == nextSun)
        #expect(WeeklyGoalRules.weekEnd(sun) == sat)
        #expect(WeeklyGoalRules.weekEnd(sat) == sat)
    }

    @Test func remainingIs7OnSundayDownTo1OnSaturday() {
        #expect(week.map { WeeklyGoalRules.remaining($0) } == [7, 6, 5, 4, 3, 2, 1])
        #expect(week.map { state(goal(4), $0).remaining } == [7, 6, 5, 4, 3, 2, 1])
        #expect(WeeklyGoalRules.remaining(nextSun) == 7)
    }

    @Test func neededIsTargetMinusDoneFlooredAtZero() {
        #expect(WeeklyGoalRules.needed(target: 4, done: 0) == 4)
        #expect(WeeklyGoalRules.needed(target: 4, done: 3) == 1)
        #expect(WeeklyGoalRules.needed(target: 4, done: 4) == 0)
        #expect(WeeklyGoalRules.needed(target: 2, done: 3) == 0)
    }

    // --- worked examples -----------------------------------------------------------------------

    @Test func exampleATarget4NothingLoggedWednesdayIsTheFirstMustDoDay() {
        for day in [sun, mon, tue] {
            let s = state(goal(4), day)
            #expect(s.needed == 4)
            #expect(!s.isMustDay, "\(day)")
            #expect(s.canStillHitTarget)
        }
        let w = state(goal(4), wed)
        #expect(w.target == 4)
        #expect(w.done == 0)
        #expect(w.remaining == 4)
        #expect(w.needed == 4)
        #expect(w.isMustDay)
        #expect(w.canStillHitTarget)
    }

    @Test func exampleBTarget4OneOnSundayMondayIsNotMustDo() {
        let s = state(goal(4), mon, sun)
        #expect(s.done == 1)
        #expect(s.remaining == 6)
        #expect(s.needed == 3)
        #expect(!s.isMustDay)
    }

    @Test func exampleCWednesdayLoggedThursdayMustDoThursdaySkippedFridayCannotHitSundayResets() {
        let t = state(goal(4), thu, wed)
        #expect(t.remaining == 3)
        #expect(t.needed == 3)
        #expect(t.isMustDay)
        #expect(t.canStillHitTarget)

        let f = state(goal(4), fri, wed)
        #expect(f.remaining == 2)
        #expect(f.needed == 3)
        #expect(f.isMustDay)
        #expect(!f.canStillHitTarget, "can't hit the target")

        let s = state(goal(4), nextSun, wed)
        #expect(s.weekStart == nextSun)
        #expect(s.done == 0)
        #expect(s.target == 4)
        #expect(s.needed == 4)
        #expect(s.remaining == 7)
        #expect(!s.isMustDay)
        #expect(s.canStillHitTarget)
    }

    @Test func exampleDTarget4FourDoneByThursdayFridayAndSaturdayNeedNothing() {
        for day in [fri, sat] {
            let s = state(goal(4), day, sun, mon, wed, thu)
            #expect(s.done == 4)
            #expect(s.needed == 0)
            #expect(!s.isMustDay, "\(day)")
            #expect(s.canStillHitTarget)
        }
    }

    // --- target 7 ------------------------------------------------------------------------------

    @Test func target7EveryDayIsMustDoUntilItsSessionIsLogged() {
        for (i, day) in week.enumerated() {
            let before = Array(week.prefix(i))
            #expect(state(goal(7), day, logged: before).isMustDay, "\(day) before its session")
            let after = state(goal(7), day, logged: before + [day])
            #expect(!after.isMustDay, "\(day) once logged")
            #expect(after.doneToday)
            #expect(after.canStillHitTarget)
        }
    }

    @Test func target7ASkippedDayPutsTheTargetOutOfReachAndTheRestStillMustDo() {
        let s = state(goal(7), tue, sun)
        #expect(s.needed == 6)
        #expect(s.remaining == 5)
        #expect(s.isMustDay)
        #expect(!s.canStillHitTarget)
    }

    // --- once today is logged ------------------------------------------------------------------

    @Test func aLoggedMustDoDayIsNoLongerMustDoEvenWhenTheTargetIsOutOfReach() {
        // Example C's Friday, then the session is logged: 2 needed, Saturday is the only day left.
        let s = state(goal(4), fri, wed, fri)
        #expect(s.done == 2)
        #expect(s.needed == 2)
        #expect(s.remaining == 2)
        #expect(!s.isMustDay)
        #expect(!s.canStillHitTarget)
        // Undo brings the must-do day back.
        #expect(state(goal(4), fri, wed).isMustDay)
    }

    @Test func sessionsOfOtherWeeksAndOfLaterDaysAreNotCounted() {
        let s = state(goal(4), wed, sun.minusDays(1), sun.minusDays(7), nextSun, thu)
        #expect(s.done == 0)
        #expect(s.isMustDay)
    }

    // --- first partial week --------------------------------------------------------------------

    @Test func createdWednesdayTarget4FirstWeekTargetIs3AndWednesdayNeverMustDo() {
        let g = Goal(daysPerWeek: 4, effectiveFrom: wed)
        let w = state(g, wed)
        #expect(w.target == 3)
        #expect(w.needed == 3)
        #expect(!w.isMustDay, "the creation day never locks")

        let t = state(g, thu)
        #expect(t.remaining == 3)
        #expect(t.needed == 3)
        #expect(t.isMustDay)
    }

    @Test func createdWednesdayASessionThatDayCounts() {
        let g = Goal(daysPerWeek: 4, effectiveFrom: wed)
        let t = state(g, thu, wed)
        #expect(t.target == 3)
        #expect(t.done == 1)
        #expect(t.needed == 2)
        #expect(t.remaining == 3)
        #expect(!t.isMustDay)
    }

    @Test func theCreationDayIsNeverMustDoEvenAtTarget7OnASunday() {
        let g = Goal(daysPerWeek: 7, effectiveFrom: sun)
        let s = state(g, sun)
        #expect(s.target == 6)
        #expect(!s.isMustDay)
        #expect(state(g, mon).isMustDay)
    }

    @Test func createdSaturdayTargetIs0ThatWeekAndFullFromTheNextSunday() {
        let g = Goal(daysPerWeek: 4, effectiveFrom: sat)
        let s = state(g, sat)
        #expect(s.target == 0)
        #expect(s.needed == 0)
        #expect(!s.isMustDay)
        #expect(s.canStillHitTarget)

        let next = state(g, nextSun)
        #expect(next.target == 4)
        #expect(next.needed == 4)
        #expect(!next.isMustDay)
        #expect(state(g, nextSun.plusDays(3)).isMustDay, "Wednesday of the first full week")
    }

    @Test func firstWeekTargetIsTheSmallerOfDaysPerWeekAndDaysAfterTheCreationDay() {
        // Created Sunday..Saturday: 6, 5, 4, 3, 2, 1, 0 days come after.
        #expect(week.map { WeeklyGoalRules.targetFor(daysPerWeek: 7, effectiveFrom: $0, date: $0) } == [6, 5, 4, 3, 2, 1, 0])
        #expect(week.map { WeeklyGoalRules.targetFor(daysPerWeek: 2, effectiveFrom: $0, date: $0) } == [2, 2, 2, 2, 2, 1, 0])
        #expect(WeeklyGoalRules.targetFor(daysPerWeek: 4, effectiveFrom: wed, date: sat) == 3, "later the same week")
        #expect(WeeklyGoalRules.targetFor(daysPerWeek: 4, effectiveFrom: wed, date: nextSun) == 4, "the next week")
        #expect(WeeklyGoalRules.targetFor(daysPerWeek: 4, effectiveFrom: nextSun, date: sat) == 0, "a week before the goal started")
    }

    // --- the week strip ------------------------------------------------------------------------

    @Test func stripIsSundayToSaturdayDoneSkippedTodayComingUp() {
        let s = state(goal(4), wed, mon)
        #expect(s.days.map(\.date) == week)
        #expect(s.days.map(\.state) == [.skipped, .done, .skipped, .today, .comingUp, .comingUp, .comingUp])
        #expect(s.days.filter(\.isToday).map(\.date) == [wed])
    }

    @Test func stripTodayLoggedIsDoneAndStillMarkedToday() throws {
        let s = state(goal(4), wed, wed)
        let today = try s.days.filter(\.isToday).single()
        #expect(today.date == wed)
        #expect(today.state == .done)
    }

    @Test func stripDaysBeforeTheGoalAndTheCreationDayAreNotSkips() {
        let g = Goal(daysPerWeek: 4, effectiveFrom: tue)
        let s = state(g, fri, thu)
        #expect(s.days.map(\.state) == [.notCounted, .notCounted, .notCounted, .skipped, .done, .today, .comingUp])
        // A session on the creation day shows as done.
        #expect(state(g, fri, tue).days[2].state == DayState.done)
    }

    // --- dates: DST and zones ------------------------------------------------------------------

    /// US clocks go back on Sunday 1 November 2026: that Sunday is 25 hours long.
    @Test func dstEndWeekRemainingIsUnchangedByThe25HourDay() throws {
        let zone = try #require(TimeZone(identifier: "America/New_York"))
        let start = try #require(LocalDate.parse("2026-11-01"))
        let midnight = start.atStartOfDay().toInstant(zone: zone)
        #expect(midnight.millisUntil(start.plusDays(1).atStartOfDay().toInstant(zone: zone)) / Millis.perHour == 25)
        let days = (0...6).map { start.plusDays($0) }
        #expect(days.map { WeeklyGoalRules.remaining($0) } == [7, 6, 5, 4, 3, 2, 1])
        for day in days { #expect(WeeklyGoalRules.weekStart(day) == start) }
        // 24 hours after Sunday's midnight is still Sunday (11 pm): counting hours would be early.
        let stillSunday = midnight.plusSeconds(24 * 3600)
        #expect(stillSunday.toLocalDate(zone: zone) == start)
        #expect(WeeklyGoalRules.remaining(stillSunday.toLocalDate(zone: zone)) == 7)
        #expect(WeeklyGoalRules.remaining(stillSunday.plusSeconds(3600).toLocalDate(zone: zone)) == 6)
        let g = Goal(daysPerWeek: 4, effectiveFrom: start.minusDays(30))
        #expect(!state(g, start.plusDays(2)).isMustDay)
        #expect(state(g, start.plusDays(3)).isMustDay)
    }
}
