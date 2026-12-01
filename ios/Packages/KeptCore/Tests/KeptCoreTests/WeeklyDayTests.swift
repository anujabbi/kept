import Testing
@testable import KeptCore

/// Port of `WeeklyDayTest.kt`. Which weekly goals made a past day a must-do day, and whether their
/// sessions were logged in time (issue #165, story #176). The week is 22 to 28 November 2026,
/// Sunday to Saturday.
struct WeeklyDayTests {
    private let sunday = LocalDate.of(2026, 11, 22)
    private var wednesday: LocalDate { sunday.plusDays(3) }
    private let longAgo = LocalDate.of(2026, 11, 1)

    /// 9:00 pm that day, as a plain number: the tests only compare it with session times.
    private func due(_ date: LocalDate) -> Int { date.toEpochDay() * 24 * 60 + 21 * 60 }
    private func at(_ date: LocalDate, _ hour: Int, _ minute: Int = 0) -> Int { date.toEpochDay() * 24 * 60 + hour * 60 + minute }

    private func goal(_ title: String, _ days: Int, _ from: LocalDate? = nil, sessions: [(LocalDate, Int)]) -> WeeklyDay.Goal {
        WeeklyDay.Goal(
            title: title, daysPerWeek: days, effectiveFrom: from ?? longAgo,
            sessions: Dictionary(sessions, uniquingKeysWith: { _, last in last })
        )
    }

    private func goal(_ title: String, _ days: Int, _ from: LocalDate? = nil, _ sessions: (LocalDate, Int)...) -> WeeklyDay.Goal {
        goal(title, days, from, sessions: sessions)
    }

    private func outcome(_ date: LocalDate, _ goals: WeeklyDay.Goal...) -> WeeklyDayOutcome {
        WeeklyDay.outcome(goals: goals, date: date, dueMillis: due(date))
    }

    @Test func exampleAWednesdayWithNothingLoggedIsDueAndMissed() {
        #expect(outcome(wednesday, goal("Exercise", 4)) == WeeklyDayOutcome(due: 1, done: 0, missed: ["Exercise"]))
        // Tuesday could still be skipped: 5 days left, 4 needed.
        #expect(outcome(wednesday.minusDays(1), goal("Exercise", 4)) == .none)
    }

    @Test func aSessionCountsForTheDayOnlyWhenLoggedBeforeTheGiveUpTime() {
        func logged(_ at: Int) -> WeeklyDayOutcome { outcome(wednesday, goal("Exercise", 4, longAgo, (wednesday, at))) }
        #expect(logged(at(wednesday, 20, 59)) == WeeklyDayOutcome(due: 1, done: 1, missed: []))
        #expect(
            logged(at(wednesday, 21)) == WeeklyDayOutcome(due: 1, done: 0, missed: ["Exercise"]),
            "at the give-up minute it is late, as a habit is"
        )
        #expect(logged(at(wednesday, 23, 30)) == WeeklyDayOutcome(due: 1, done: 0, missed: ["Exercise"]))
    }

    @Test func aDayTheGoalDidNotNeedIsNotDueLoggedOrNot() {
        // Example B: one session on Sunday, Monday has 6 days left and 3 needed.
        let monday = sunday.plusDays(1)
        #expect(outcome(monday, goal("Exercise", 4, longAgo, (sunday, at(sunday, 9)))) == .none)
        // Example D: 4 done by Thursday, so Friday and Saturday are free.
        let four = (0...3).map { i -> (LocalDate, Int) in
            let d = sunday.plusDays(i)
            return (d, at(d, 9))
        }
        #expect(outcome(sunday.plusDays(5), goal("Exercise", 4, longAgo, sessions: four)) == .none)
        #expect(outcome(sunday.plusDays(6), goal("Exercise", 4, longAgo, sessions: four)) == .none)
    }

    @Test func theDayIsJudgedByTheSessionsLoggedUpToItNotByLaterOnes() {
        // Wednesday was skipped; the sessions on Thursday and Friday do not make it any less due.
        let thursday = wednesday.plusDays(1)
        let g = goal("Exercise", 4, longAgo, (thursday, at(thursday, 9)), (thursday.plusDays(1), at(thursday.plusDays(1), 9)))
        #expect(outcome(wednesday, g) == WeeklyDayOutcome(due: 1, done: 0, missed: ["Exercise"]))
    }

    @Test func aLateSessionStillCountsTowardTheWeekOnTheDaysAfter() {
        // Wednesday's session came after the give-up time: Wednesday is missed, but Thursday owes 3 in 3 days, not 4.
        let late = goal("Exercise", 4, longAgo, (wednesday, at(wednesday, 22)))
        let thursday = wednesday.plusDays(1)
        #expect(outcome(wednesday, late) == WeeklyDayOutcome(due: 1, done: 0, missed: ["Exercise"]))
        #expect(outcome(thursday, late) == WeeklyDayOutcome(due: 1, done: 0, missed: ["Exercise"]))
        // With two more in time on Thursday and Friday, Saturday still owes the fourth.
        let friday = thursday.plusDays(1)
        let three = goal("Exercise", 4, longAgo, (wednesday, at(wednesday, 22)), (thursday, at(thursday, 9)), (friday, at(friday, 9)))
        #expect(outcome(friday, three) == WeeklyDayOutcome(due: 1, done: 1, missed: []))
        #expect(outcome(friday.plusDays(1), three) == WeeklyDayOutcome(due: 1, done: 0, missed: ["Exercise"]))
    }

    @Test func theDayAGoalIsSetAndTheDaysBeforeItNeverCount() {
        // Set on Wednesday at 7 a week: Wednesday itself is free, and so is every day before it.
        let set = goal("Exercise", 7, wednesday)
        #expect(outcome(wednesday, set) == .none)
        #expect(outcome(wednesday.minusDays(1), set) == .none)
        #expect(outcome(sunday, set) == .none)
        #expect(outcome(sunday.minusDays(1), set) == .none, "the week before it existed")
        #expect(
            outcome(wednesday.plusDays(1), set) == WeeklyDayOutcome(due: 1, done: 0, missed: ["Exercise"]),
            "Thursday, its first counted day"
        )
    }

    @Test func theFirstPartialWeekUsesTheReducedTarget() {
        // Set on Wednesday at 4 a week: the first week asks for 3, Thursday to Saturday.
        let thursday = wednesday.plusDays(1)
        #expect(outcome(thursday, goal("Exercise", 4, wednesday)) == WeeklyDayOutcome(due: 1, done: 0, missed: ["Exercise"]))
        // A session on the day it was set counts, so Thursday needs 2 of 3 days and is free.
        #expect(outcome(thursday, goal("Exercise", 4, wednesday, (wednesday, at(wednesday, 18)))) == .none)
        // Set on Saturday: nothing is asked that week; the full target starts on Sunday.
        let saturday = sunday.plusDays(6)
        #expect(outcome(saturday, goal("Exercise", 7, saturday)) == .none)
        #expect(outcome(saturday.plusDays(1), goal("Exercise", 7, saturday)) == WeeklyDayOutcome(due: 1, done: 0, missed: ["Exercise"]))
    }

    @Test func eachDayIsJudgedInItsOwnSundayToSaturdayWeek() {
        let saturday = sunday.plusDays(6)
        let nextSunday = sunday.plusDays(7)
        // One a week, nothing logged: Saturday is the last chance; the next Sunday starts again with 7 days.
        #expect(outcome(saturday, goal("Read", 1)) == WeeklyDayOutcome(due: 1, done: 0, missed: ["Read"]))
        #expect(outcome(nextSunday, goal("Read", 1)) == .none)
        // Last week's sessions do not count for the new week: 7 a week is due again on Sunday.
        let lastWeek = (0...6).map { i -> (LocalDate, Int) in
            let d = sunday.plusDays(i)
            return (d, at(d, 9))
        }
        #expect(
            outcome(nextSunday, goal("Stretch", 7, longAgo, sessions: lastWeek)) == WeeklyDayOutcome(due: 1, done: 0, missed: ["Stretch"])
        )
    }

    @Test func twoGoalsDueOnOneDayAreCountedApartAndNamedInTheirOrder() {
        let exercise = goal("Exercise", 4, longAgo, (wednesday, at(wednesday, 9)))
        let read = goal("Read", 4)
        let onTrack = goal("Study", 2)
        #expect(outcome(wednesday, exercise, read, onTrack) == WeeklyDayOutcome(due: 2, done: 1, missed: ["Read"]))
        #expect(outcome(wednesday, read, goal("Exercise", 4)) == WeeklyDayOutcome(due: 2, done: 0, missed: ["Read", "Exercise"]))
        #expect(outcome(wednesday) == .none)
    }

    @Test func theWordsForAMissedSession() {
        #expect(WeeklyMissedCopy.sentence(["Exercise"]) == "Exercise wasn't logged in time.")
        #expect(WeeklyMissedCopy.sentence(["Exercise", "Read"]) == "Exercise and Read weren't logged in time.")
        #expect(WeeklyMissedCopy.sentence(["Exercise", "Read", "Study"]) == "Exercise, Read and Study weren't logged in time.")
        #expect(WeeklyMissedCopy.historyLine(["Exercise"]) == "Weekly goal missed: Exercise")
        #expect(WeeklyMissedCopy.historyLine(["Exercise", "Read"]) == "Weekly goals missed: Exercise, Read")
        // Stored one per line and read back; an old row's empty column names nothing.
        #expect(WeeklyMissedCopy.read(WeeklyMissedCopy.store(["Exercise", "Read Dune"])) == ["Exercise", "Read Dune"])
        #expect(WeeklyMissedCopy.read("") == [])
    }
}
