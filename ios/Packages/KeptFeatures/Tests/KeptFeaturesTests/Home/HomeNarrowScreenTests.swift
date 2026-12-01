// Port of feature/home/HomeNarrowScreenTest.kt.

import KeptCore
import KeptData
import Testing
@testable import KeptFeatures

/// Home on a small phone, 360 × 640pt (spec, Fit and finish): Sprig clears the text in every
/// state, and both layouts at font 1.0 and 2.0 are held to the Android goldens `home_360_*`.
@MainActor
struct HomeNarrowScreenTests {
    @Test func sprigNeverOverlapsTheHeadlineBlock() throws {
        try assertSprigClearsText(screen: .narrow)
    }

    @Test func sprigSitsBehindTheHill() throws {
        try assertSprigSitsBehindHill(screen: .narrow)
    }

    nonisolated static let shots: [HomeShot] = [
        HomeShot(golden: "home_360_0of2_font1.0", fontScale: 1) { HomeFixtures.state(total: 2, done: 0) },
        HomeShot(golden: "home_360_2of2_font2.0", fontScale: 2) { HomeFixtures.state(total: 2, done: 2) },
        HomeShot(golden: "home_360_0of6_font1.0", fontScale: 1) { HomeFixtures.state(total: 6, done: 0) },
        HomeShot(golden: "home_360_6of6_font2.0", fontScale: 2) { HomeFixtures.state(total: 6, done: 6) },
        // The weekly card (story #174) on the small phone, scrolled into view.
        HomeShot(golden: "home_360_weekly_today_counts_font1.0", fontScale: 1, scrollTo: "home_weekly_card_1") {
            HomeFixtures.state(total: 2, done: 1, weekly: [HomeFixtures.todayCounts()])
        },
        HomeShot(golden: "home_360_weekly_today_counts_font2.0", fontScale: 2, scrollTo: "home_weekly_card_1") {
            HomeFixtures.state(total: 2, done: 1, weekly: [HomeFixtures.todayCounts()])
        },
        HomeShot(golden: "home_360_weekly_add_font1.0", fontScale: 1, scrollTo: "home_weekly_add") { HomeFixtures.state(total: 2, done: 0) },
        HomeShot(golden: "home_360_weekly_add_font2.0", fontScale: 2, scrollTo: "home_weekly_add", limit: 0.003) { HomeFixtures.state(total: 2, done: 0) },
    ]

    /// `done0of2`, `done2of2_font2`, `done0of6`, `done6of6_font2`, `weeklyTodayCounts`,
    /// `weeklyTodayCounts_font2`, `weeklyAdd` and `weeklyAdd_font2`: one case for each golden.
    @Test(arguments: shots)
    func matchesTheAndroidGolden(_ shot: HomeShot) async throws {
        try await HomeGolden.check(shot)
    }

    @Test func headlineNeverBreaksInsideAWord() throws {
        try assertHomeHeadlineWhole(screen: .narrow)
    }
}
