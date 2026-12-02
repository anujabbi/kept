// Port of feature/home/HomeWeeklyScreenshotTest.kt.

import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// Home's weekly card (weekly goals mockup 4; issue #165, story #174) at 412 × 915pt, font scale
/// 1.0 and 2.0: on track, today counts, a complete week, and the "Add a weekly goal" row. Each
/// shot is scrolled so the part it is about is on screen, as the Android test scrolls it, and held
/// to the golden `app/src/test/screenshots/home_weekly_*`.
@MainActor
struct HomeWeeklyScreenshotTests {
    private nonisolated static func card(_ name: String, _ fontScale: Double, _ goal: @escaping @Sendable () -> WeeklyGoalWeek) -> HomeShot {
        HomeShot(golden: "home_weekly_\(name)_font\(fontScale == 1 ? "1.0" : "2.0")", fontScale: fontScale, scrollTo: "home_weekly_card_1") {
            HomeFixtures.state(total: 2, done: 1, weekly: [goal()])
        }
    }

    nonisolated static let shots: [HomeShot] = [
        card("on_track", 1) { HomeFixtures.onTrack() },
        card("on_track", 2) { HomeFixtures.onTrack() },
        card("today_counts", 1) { HomeFixtures.todayCounts() },
        card("today_counts", 2) { HomeFixtures.todayCounts() },
        card("complete", 1) { HomeFixtures.completeWeek() },
        card("complete", 2) { HomeFixtures.completeWeek() },
        HomeShot(golden: "home_weekly_add_font1.0", fontScale: 1, scrollTo: "home_weekly_add") { HomeFixtures.state(total: 1, done: 0) },
        HomeShot(golden: "home_weekly_add_font2.0", fontScale: 2, scrollTo: "home_weekly_add") { HomeFixtures.state(total: 1, done: 0) },
        // The first partial week: 4 a week, set today (Wednesday), so this week asks for 3 (Thursday to
        // Saturday). The card reads "0 of 3" on three segments, Su to Tu are not counted, no lock today.
        card("first_week", 1) { HomeFixtures.goal(1, "Practice", 4, from: HomeFixtures.today) },
        // Three goals under two habits, as the page opens and scrolled to the last card.
        HomeShot(golden: "home_weekly_three_font1.0", fontScale: 1) { HomeFixtures.state(total: 2, done: 1, weekly: HomeFixtures.threeGoals()) },
        HomeShot(golden: "home_weekly_three_end_font1.0", fontScale: 1, scrollTo: "home_shield") { HomeFixtures.state(total: 2, done: 1, weekly: HomeFixtures.threeGoals()) },
        // Six habits: the cards end the habit list, which is the part that scrolls.
        HomeShot(golden: "home_weekly_compact_font1.0", fontScale: 1, scrollTo: "home_weekly_card_1") { HomeFixtures.state(total: 6, done: 2, weekly: [HomeFixtures.onTrack()]) },
        HomeShot(golden: "home_weekly_compact_font2.0", fontScale: 2, scrollTo: "home_weekly_card_1") { HomeFixtures.state(total: 6, done: 2, weekly: [HomeFixtures.onTrack()]) },
        HomeShot(golden: "home_weekly_compact_add_font1.0", fontScale: 1, scrollTo: "home_weekly_add") { HomeFixtures.state(total: 6, done: 2) },
        // No habits yet, one goal.
        HomeShot(golden: "home_weekly_no_habits_font1.0", fontScale: 1) { HomeFixtures.state(total: 0, done: 0, weekly: [HomeFixtures.todayCounts()]) },
    ]

    @Test(arguments: shots)
    func matchesTheAndroidGolden(_ shot: HomeShot) async throws {
        try await HomeGolden.check(shot)
    }
}
