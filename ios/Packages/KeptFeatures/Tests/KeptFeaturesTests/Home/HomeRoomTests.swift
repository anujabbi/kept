// Port of feature/home/HomeRoomTest.kt.

import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// Home has room for today's habits and the weekly card (#218): one compact sky for every habit
/// count, and "Last 7 days" and the shield scroll with the page under the weekly card.
@MainActor
struct HomeRoomTests {
    /// Home just after onboarding: Read and Meditate every day, Exercise 4 days a week, set today (a Wednesday).
    private func afterOnboarding(habits: Int = 2) -> HomeUiState {
        let rows = [("Read", 10, "pages"), ("Meditate", 20, "min")] + ["Practice", "Study", "Stretch"].map { ($0, 20, "min") }
        let today = TodaySummary(
            habits: rows.prefix(habits).enumerated().map { i, row in
                HabitToday(
                    habit: HabitEntity(id: i + 1, title: row.0, iconKey: "book", proofType: .manual, targetValue: row.1, unit: row.2, createdAt: 0),
                    entry: nil, dueMillis: HomeFixtures.due
                )
            }
        )
        let exercise = HomeFixtures.goal(1, "Exercise", 4, from: HomeFixtures.today, target: (30, "min"))
        var s = HomeFixtures.state(total: 0, done: 0, firstLanding: true, weekly: [exercise])
        s.today = today
        return s
    }

    /// `KeptTabBar`'s height.
    private let tabBar = 74.0

    /// The Android emulator's system bars, which a render draws no more than Robolectric does.
    private let statusBar = 49.0
    private let navBar = 24.0

    @Test func afterOnboardingTheBannerBothHabitsAndTheWholeWeeklyCardShowWithoutScrolling() throws {
        let tags = try Tags.home(afterOnboarding())
        // A render draws no system bars; the kept_api35 emulator (412 x 915) has a 49pt status
        // bar, which pushes the page down, and a 24pt navigation bar under the tab bar.
        let tabTop = Screen.phone.heightPoints - tabBar - navBar
        for tag in ["home_first_landing", "home_habit_1", "home_habit_2", "home_weekly_card_1"] {
            let end = try tags.bottom(tag) + statusBar
            #expect(end <= tabTop, "\(tag) ends at \(end)pt, under the tab bar at \(tabTop)pt")
        }
        // The sky is compact: the crest sits about 156pt down, not 396.
        let crest = try tags.top("home_crest")
        #expect((150.0...170.0).contains(crest), "crest at \(crest)")
        #expect(abs(try tags.frame("home_sprig").width - 150) <= 0.5)
    }

    @Test func with2HabitsTheLastSevenDaysAndTheShieldScrollUnderTheWeeklyCard() throws {
        let tags = try Tags.home(afterOnboarding())
        #expect(try tags.frame("home_page").insetBy(dx: -0.5, dy: -0.5).contains(try tags.frame("home_week")), "the week is part of the page")
        #expect(try tags.top("home_week") >= tags.bottom("home_weekly_card_1"), "the week comes after the card")
        let before = try tags.top("home_shield")
        let after = try Tags.home(afterOnboarding(), scrolledTo: "home_shield").top("home_shield")
        #expect(after < before, "the shield moved with the page (\(before) to \(after))")
    }

    @Test func with5HabitsTheWeekStillScrollsWithThePage() throws {
        let tags = try Tags.home(afterOnboarding(habits: 5))
        #expect(try tags.frame("home_page").insetBy(dx: -0.5, dy: -0.5).contains(try tags.frame("home_week")), "the week is part of the page")
        let before = try tags.top("home_shield")
        let after = try Tags.home(afterOnboarding(habits: 5), scrolledTo: "home_shield").top("home_shield")
        #expect(after < before, "the shield moved with the page (\(before) to \(after))")
        #expect(!tags.has("home_habit_list"))
    }

    @Test func atFont2TheWeeklyTodayRowKeepsItsTitleWhole() throws {
        let tags = try Tags.home(afterOnboarding(), fontScale: 2, scrolledTo: "home_weekly_today_1")
        let row = try tags.frame("home_weekly_today_1")
        // Inside the row: 14pt sides, the 28pt dot and 12pt before the words.
        let room = row.width - 2 * 14 - 28 - 12
        let title = DaybreakType.rowTitle.measure(text: "Exercise", width: room, fontScale: 2)
        let detail = DaybreakType.caption.measure(text: WeeklyCardCopy.todayRow("30\u{00A0}min"), width: room, fontScale: 2)
        let oneLine = DaybreakType.rowTitle.measure(text: "Exercise", width: nil, fontScale: 2)
        #expect(title.height == oneLine.height, "\"Exercise\" is split across lines beside \"Today · 30 min\"")
        // The detail went under the title instead: the row is as tall as the two and its padding.
        #expect(abs(row.height - (title.height + detail.height + 16)) <= 1, "the row is \(row.height)pt for a \(title.height)pt title over a \(detail.height)pt detail")
    }

    @Test func aGoalSetMidWeekSaysWhyThisWeekAsksForFewer() throws {
        let s = afterOnboarding()
        #expect(try Tags.home(s).has("home_weekly_first_week_1"))
        let line = try #require(weeklyCard(s.weeklyGoals[0], lockEndedToday: s.pastDue).firstWeekLine)
        #expect(line.replacing("\u{00A0}", with: " ") == "First week: 3 days left, so 3 this week")
    }

    @Test func aGoalPastItsFirstWeekHasNoSuchLine() throws {
        let s = HomeFixtures.state(total: 2, done: 0, weekly: [HomeFixtures.onTrack()])
        #expect(!(try Tags.home(s).has("home_weekly_first_week_1")))
        #expect(weeklyCard(s.weeklyGoals[0], lockEndedToday: s.pastDue).firstWeekLine == nil)
    }
}
