// Port of feature/home/HomeWeeklyBehaviourTest.kt.

import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// Home's weekly cards and the "Add a weekly goal" row (issue #165, Home; story #174).
///
/// A card's words are read off what Home hands the view that draws it (`weeklyCard`), where it
/// sits off a layout of Home, and a tap or a hold is made on Home in a window (`LiveStage`).
@MainActor
@Suite(.serialized)
struct HomeWeeklyBehaviourTests {
    private func with(_ goals: WeeklyGoalWeek..., habits: Int = 2, done: Int = 0) -> HomeUiState {
        HomeFixtures.state(total: habits, done: done, weekly: goals)
    }

    private func plain(_ text: String) -> String { text.replacing(String(WeeklyCardCopy.nbsp), with: " ") }

    private func card(_ s: HomeUiState, _ id: Int) throws -> WeeklyCard {
        weeklyCard(try #require(s.weeklyGoals.first { $0.id == id }), lockEndedToday: s.pastDue)
    }

    private func title(_ s: HomeUiState, _ id: Int) throws -> String { plain(try card(s, id).title) }

    /// What VoiceOver hears for the seven cells of goal `id`'s strip, Sunday first.
    private func strip(_ s: HomeUiState, _ id: Int) throws -> [String] { try card(s, id).days.map(\.spoken) }

    /// The two texts of goal `id`'s today row: the activity and the row's detail.
    private func todayRow(_ s: HomeUiState, _ id: Int) throws -> [String] {
        let goal = try #require(s.weeklyGoals.first { $0.id == id })
        return [goal.goal.title, plain(try card(s, id).todayDetail)]
    }

    // --- no goal ---------------------------------------------------------------------------------

    @Test func withNoWeeklyGoalHomeOffersAddAndItOpensSetup() async throws {
        let s = HomeFixtures.state(total: 2, done: 0)
        #expect(WeeklyCardCopy.section == "This week")
        #expect(WeeklyCardCopy.span == "Sun to Sat")
        #expect(WeeklyCardCopy.add == "Add a weekly goal")
        #expect(WeeklyCardCopy.addLine == "For things you don't need to do every day.")
        let tags = try Tags.home(s, scrolledTo: "home_weekly_add")
        #expect(try tags.isDisplayed("home_weekly_add"))
        #expect(!tags.has("home_weekly_card_1"))

        try await LiveStage.whenClicksLand {
            let calls = HomeCalls()
            let stage = LiveStage { HomeFrame(s: s, actions: calls.actions()) }
            defer { stage.close() }
            await stage.settle()
            try await stage.click("home_weekly_add")
            #expect(calls.addWeekly == 1)
            #expect(calls.habits == 0, "it is not the add-a-habit row")
        }
    }

    @Test func theAddRowIsOfferedInEveryLayoutAndOnTheEmptyHome() throws {
        for n in [0, 1, 3, 4, 6, 10] {
            let tags = try Tags.home(HomeFixtures.state(total: n, done: 0), scrolledTo: "home_weekly_add")
            #expect(try tags.isDisplayed("home_weekly_add"), "\(n) habits")
        }
    }

    @Test func onceThereIsAGoalTheAddRowGivesWayToItsCard() throws {
        let tags = try Tags.home(with(HomeFixtures.exampleB()))
        #expect(!tags.has("home_weekly_add"))
        #expect(tags.has("home_weekly_card_1"))
    }

    // --- the card --------------------------------------------------------------------------------

    @Test func exampleBReads1Of4WithSundayDoneMondayTodayAndNoLock() throws {
        let s = with(HomeFixtures.exampleB())
        #expect(try title(s, 1) == "Exercise · 1 of 4 this week")
        #expect(try strip(s, 1) == [
            "Sunday, done", "Monday, today, not done yet", "Tuesday, coming up", "Wednesday, coming up",
            "Thursday, coming up", "Friday, coming up", "Saturday, coming up",
        ])
        #expect(try card(s, 1).status.line == "On track, no lock")
    }

    @Test func exampleAShowsThreeSkippedDaysAndSaysTodayCounts() throws {
        let s = with(HomeFixtures.todayCounts())
        #expect(try title(s, 1) == "Exercise · 0 of 4 this week")
        #expect(try strip(s, 1) == [
            "Sunday, skipped", "Monday, skipped", "Tuesday, skipped", "Wednesday, today, not done yet",
            "Thursday, coming up", "Friday, coming up", "Saturday, coming up",
        ])
        #expect(try card(s, 1).status.line == "Today counts: apps lock until it's done")
    }

    @Test func daysBeforeTheGoalWasSetAreSpokenAsNotCounted() throws {
        let s = with(HomeFixtures.goal(1, "Practice", 2, from: HomeFixtures.sunday.plusDays(2)))
        #expect(try title(s, 1) == "Practice · 0 of 2 this week")
        #expect(Array(try strip(s, 1).prefix(4)) == ["Sunday, not counted", "Monday, not counted", "Tuesday, not counted", "Wednesday, today, not done yet"])
    }

    @Test func theNextSundayReads0Of4WithAnEmptyStrip() throws {
        let s = with(HomeFixtures.goal(1, "Exercise", 4, on: HomeFixtures.sunday.plusDays(7)))
        #expect(try title(s, 1) == "Exercise · 0 of 4 this week")
        #expect(try strip(s, 1) == ["Sunday, today, not done yet"] + ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"].map { "\($0), coming up" })
        #expect(try card(s, 1).status.line == "On track, no lock")
    }

    // --- mark done and undo ----------------------------------------------------------------------

    @Test func tappingTodayLogsTheSessionAndHoldingItOnceDoneUndoesIt() async throws {
        let todo = with(HomeFixtures.exampleB())
        #expect(try !card(todo, 1).doneToday)
        // Logged: the count, today's cell and the row follow.
        let logged = with(HomeFixtures.goal(1, "Exercise", 4, 0, 1, on: HomeFixtures.sunday.plusDays(1)))
        #expect(try title(logged, 1) == "Exercise · 2 of 4 this week")
        #expect(try strip(logged, 1)[1] == "Monday, today, done")
        #expect(try card(logged, 1).doneToday)

        try await LiveStage.whenClicksLand {
            let calls = HomeCalls()
            let stage = LiveStage { HomeFrame(s: todo, actions: calls.actions()) }
            defer { stage.close() }
            await stage.settle()
            try await stage.click("home_weekly_today_1")
            #expect(calls.weeklyDone == [1])

            stage.show { HomeFrame(s: logged, actions: calls.actions()) }
            await stage.settle()
            // Tapping a done row, once or twice, asks for nothing.
            try await stage.click("home_weekly_today_1")
            try await stage.click("home_weekly_today_1")
            #expect(calls.weeklyDone == [1], "a done session is not logged again")
            #expect(calls.weeklyUndone.isEmpty)

            try await stage.longClick("home_weekly_today_1")
            #expect(calls.weeklyUndone == [1])
            #expect(calls.completed.isEmpty, "logging a weekly session never ticks a habit")
        }
    }

    @Test func aGoalWithATargetShowsItOnTheTodayRowAndOneTapLogsTheSession() async throws {
        let todo = with(HomeFixtures.goal(1, "Exercise", 4, 0, on: HomeFixtures.sunday.plusDays(1), target: (30, "min")))
        #expect(try title(todo, 1) == "Exercise · 1 of 4 this week", "the title keeps its cadence")
        #expect(try todayRow(todo, 1) == ["Exercise", "Today · 30 min"])
        let logged = with(HomeFixtures.goal(1, "Exercise", 4, 0, 1, on: HomeFixtures.sunday.plusDays(1), target: (30, "min")))
        #expect(try title(logged, 1) == "Exercise · 2 of 4 this week")

        try await LiveStage.whenClicksLand {
            let calls = HomeCalls()
            let stage = LiveStage { HomeFrame(s: todo, actions: calls.actions()) }
            defer { stage.close() }
            await stage.settle()
            try await stage.click("home_weekly_today_1")
            #expect(calls.weeklyDone == [1], "one tap, one session, as a goal without a target")
            stage.show { HomeFrame(s: logged, actions: calls.actions()) }
            await stage.settle()
            try await stage.longClick("home_weekly_today_1")
            #expect(calls.weeklyUndone == [1])
        }
    }

    @Test func aGoalWithNoTargetReadsTodayAsBefore() throws {
        #expect(try todayRow(with(HomeFixtures.exampleB()), 1) == ["Exercise", "Today"])
    }

    @Test func eachCardLogsItsOwnGoal() async throws {
        let s = HomeFixtures.state(total: 2, done: 0, weekly: HomeFixtures.threeGoals())
        try await LiveStage.whenClicksLand {
            let calls = HomeCalls()
            let stage = LiveStage { HomeFrame(s: s, actions: calls.actions()) }
            defer { stage.close() }
            await stage.settle()
            // The window cannot scroll, so the page is drawn where a scroll would leave it.
            for id in [3, 2] {
                stage.show { HomeFrame(s: s, actions: calls.actions()) }
                await stage.settle()
                let scroll = try stage.tags.scroll(to: "home_weekly_today_\(id)")
                stage.show { HomeFrame(s: s, actions: calls.actions()).environment(\.homeRenderScroll, scroll) }
                await stage.settle()
                try await stage.click("home_weekly_today_\(id)")
            }
            #expect(calls.weeklyDone == [3, 2])
        }
    }

    // --- three goals, and the habits -------------------------------------------------------------

    @Test func threeGoalsAreThreeCardsAndTheHabitsAndTheirCountDoNotChange() throws {
        let alone = HomeFixtures.state(total: 2, done: 1)
        let s = HomeFixtures.state(total: 2, done: 1, weekly: HomeFixtures.threeGoals())
        let tags = try Tags.home(s)
        for id in 1...3 { #expect(tags.has("home_weekly_card_\(id)")) }
        #expect(try title(s, 1) == "Exercise · 2 of 4 this week")
        #expect(try title(s, 2) == "Read · 1 of 5 this week")
        #expect(try title(s, 3) == "Practice · 0 of 2 this week")
        // "Today" still counts the two habits alone. The headline counts what the lock waits for
        // (story #175): the habit left and Read's must-do session (5 a week, 1 done by Wednesday).
        #expect(HomeCopy.count(done: s.today.done, total: s.today.total) == "1 of 2")
        #expect(alone.headline == "One to go.")
        #expect(s.headline == "Two to go.")
        #expect(s.line == alone.line)
        #expect(tags.has("home_habit_1"))
        #expect(tags.has("home_habit_2"))
        #expect(s.today.total == 2)
    }

    @Test func aGoalDoesNotMakeHomeCompactOrCountAsAHabit() throws {
        let s = HomeFixtures.state(total: 3, done: 0, weekly: HomeFixtures.threeGoals())
        #expect(HomeCopy.count(done: s.today.done, total: s.today.total) == "0 of 3")
        // Three habits keep their roomy rows.
        #expect(try Tags.home(s).frame("home_habit_3").height >= 68)
    }

    // --- where the section sits ------------------------------------------------------------------

    @Test func cardsFollowTheHabitsAndComeBeforeTheLastSevenDays() throws {
        let tags = try Tags.home(with(HomeFixtures.onTrack()))
        #expect(try tags.top("home_weekly") >= tags.bottom("home_habit_2"))
        #expect(try tags.bottom("home_weekly_card_1") <= tags.top("home_shield"))
    }

    @Test func withNoGoalTheAddRowComesAfterTheShieldSoTheWeekStaysOnTheFirstScreen() throws {
        let tags = try Tags.home(HomeFixtures.state(total: 3, done: 0))
        #expect(try tags.top("home_weekly") >= tags.bottom("home_shield"))
    }

    @Test func withCompactRowsTheSectionFollowsTheLastHabitAndTheWeekFollowsIt() throws {
        let s = HomeFixtures.state(total: 6, done: 0, weekly: [HomeFixtures.onTrack()])
        #expect(try Tags.home(s, scrolledTo: "home_weekly_today_1").isDisplayed("home_weekly_today_1"))
        let tags = try Tags.home(s)
        #expect(try tags.top("home_weekly") >= tags.bottom("home_habit_6"))
        // Since #218 the week and the shield scroll with the page, under the section.
        #expect(try tags.top("home_shield") >= tags.bottom("home_weekly"))
    }

    @Test func theEmptyHomeKeepsAddAHabitFirst() throws {
        let s = HomeFixtures.state(total: 0, done: 0, weekly: [HomeFixtures.onTrack()])
        #expect(s.headline == "Add a habit.")
        let tags = try Tags.home(s)
        #expect(try tags.top("home_weekly") >= tags.bottom("home_add_first"))
        #expect(try Tags.home(s, scrolledTo: "home_weekly_today_1").isDisplayed("home_weekly_today_1"))
    }

    // --- accessibility ---------------------------------------------------------------------------

    /// Every tappable part of the section is laid out at least 48 × 48pt.
    private func assertSectionTappable(_ s: HomeUiState, fontScale: Double, _ at: String) throws {
        let tags = try Tags.home(s, fontScale: fontScale)
        let tappable = (s.weeklyGoals.isEmpty ? ["home_weekly_add"] : []) + s.weeklyGoals.map { "home_weekly_today_\($0.id)" }
        #expect(!tappable.isEmpty, "\(at): found tappable parts")
        for tag in tappable {
            let frame = try tags.frame(tag)
            #expect(frame.width >= 47.9, "\(at): \(tag) is \(frame.width)pt wide")
            #expect(frame.height >= 47.9, "\(at): \(tag) is \(frame.height)pt tall")
        }
    }

    @Test func tappablePartsAre48dpAndLabelled() throws {
        for f in [1.0, 2.0] {
            try assertSectionTappable(HomeFixtures.state(total: 2, done: 0), fontScale: f, "add row at \(f)")
            try assertSectionTappable(HomeFixtures.state(total: 2, done: 0, weekly: HomeFixtures.threeGoals()), fontScale: f, "cards at \(f)")
            try assertSectionTappable(HomeFixtures.state(total: 6, done: 0, weekly: [HomeFixtures.completeWeek()]), fontScale: f, "compact at \(f)")
        }
        // What VoiceOver reads for the parts: the add row's two lines, and each today row's.
        #expect(!WeeklyCardCopy.add.isEmpty && !WeeklyCardCopy.addLine.isEmpty)
        let s = HomeFixtures.state(total: 2, done: 0, weekly: HomeFixtures.threeGoals())
        for goal in s.weeklyGoals { #expect(try todayRow(s, goal.id).allSatisfy { !$0.isEmpty }) }
    }

    @Test func theTodayRowSaysWhatATapAndAHoldDo() throws {
        // The row is KeptUI's `DaybreakHabitRow`, which carries "Mark done" and "Undo" for VoiceOver.
        // Home decides which of the two the row is in, and what it reads.
        let todo = with(HomeFixtures.todayCounts())
        #expect(try !card(todo, 1).doneToday)
        #expect(try todayRow(todo, 1) == ["Exercise", "Today"])
        #expect(try card(with(HomeFixtures.completeWeek()), 1).doneToday)
    }

    @Test func theTitleNeverBreaksInsideAWordAndTheStripStaysInsideTheCard() throws {
        let titleStyle = DaybreakType.rowTitle.copy(fontSize: 17, lineHeight: 22, fontWeight: .extraBold)
        for f in [1.0, 1.3, 2.0] {
            let s = HomeFixtures.state(
                total: 2, done: 0,
                weekly: [HomeFixtures.goal(1, "Practice the double bass now", 7), HomeFixtures.goal(2, "Exercise", 4, 0, 2)]
            )
            let tags = try Tags.home(s, fontScale: f)
            for id in 1...2 {
                let card = try tags.frame("home_weekly_card_\(id)")
                // No word of the title is wider than the card's 16pt-padded inside, so none is split.
                for word in try self.card(s, id).title.split(separator: " ") {
                    let width = titleStyle.width(text: String(word), fontScale: f)
                    #expect(width <= card.width - 32, "title \(id) at \(f): \"\(word)\" is \(width)pt in \(card.width - 32)pt")
                }
                #expect(try tags.frame("home_weekly_title_\(id)").maxX <= card.maxX - 16 + 0.5)
                // Every strip cell stays inside the card, all seven on one row.
                let cells = try (0..<7).map { try tags.frame("home_weekly_strip_\(id)_\($0)") }
                #expect(!tags.has("home_weekly_strip_\(id)_7"))
                for cell in cells {
                    #expect(cell.minX >= card.minX && cell.maxX <= card.maxX, "cell \(cell.minX)..\(cell.maxX) in card \(card.minX)..\(card.maxX) at \(f)")
                }
                #expect(Set(cells.map(\.minY)).count == 1, "cells are level at \(f)")
            }
        }
    }
}
