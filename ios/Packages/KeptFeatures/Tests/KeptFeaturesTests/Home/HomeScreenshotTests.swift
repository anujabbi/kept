// Port of feature/home/HomeScreenshotTest.kt.

import CoreGraphics
import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// A Home golden: its name in `app/src/test/screenshots`, and how the Android test took it.
struct HomeShot: Sendable, CustomTestStringConvertible {
    let golden: String
    let fontScale: Double
    /// The tag the Android test scrolled to, or nil for a page as it opens.
    var scrollTo: String?
    var shieldOpen = false
    /// The most pixels that may be apart from the golden once a shift of a few pixels is allowed
    /// for (`GoldenPixels.shareApart`). What is left on a matching screen is the dash pattern of
    /// a dashed ring, which starts elsewhere, and the odd word a few pixels wider.
    var limit = 0.002
    let state: @Sendable () -> HomeUiState

    var testDescription: String { golden }
}

/// How far a render is from its golden.
struct GoldenDifference {
    /// The share of pixels clearly apart, pixel for pixel: mostly the edges of letters.
    let share: Double
    /// The share still apart when either picture may shift a few pixels.
    let apart: Double

    /// Compares the two pictures off the main thread, which the other tests need meanwhile, and
    /// lays them side by side in `$KEPT_RENDER_DIR`.
    @MainActor
    static func between(_ name: String, golden: CGImage, render: CGImage) async throws -> GoldenDifference {
        #expect(render.width == golden.width && render.height == golden.height)
        let theirs = try #require(GoldenPixels(golden))
        let ours = try #require(GoldenPixels(render))
        let compared = await Task.detached { (ours.difference(from: theirs), ours.shareApart(from: theirs)) }.value
        let difference = try #require(compared.0)
        let row = Comparison(name: name, android: golden, ios: render, map: difference.map.image, share: difference.share)
        try Render.png(ComparisonRow(comparison: row, width: 412).padding(12).background(DaybreakColors.cream), width: 3 * 420 + 24, scale: 1.5, name: "ios_\(name)-vs-android")
        let result = GoldenDifference(share: difference.share, apart: try #require(compared.1))
        print("GOLDEN \(name) \(String(format: "%.3f", result.share * 100))% apart, \(String(format: "%.3f", result.apart * 100))% after a \(GoldenPixels.shift)px shift")
        return result
    }
}

@MainActor
enum HomeGolden {
    /// Draws `shot` (scrolled as the Android test scrolled it), lays it beside its golden in
    /// `$KEPT_RENDER_DIR`, and returns how far apart they are.
    static func compare(_ shot: HomeShot) async throws -> GoldenDifference {
        let golden = try #require(Goldens.golden(shot.golden), "missing golden \(shot.golden)")
        let screen = Screen(width: golden.width, height: golden.height)
        let name = "ios_\(shot.golden)"
        var render = try HomeRender.draw(name, shot.state(), fontScale: shot.fontScale, screen: screen, shieldOpen: shot.shieldOpen)
        if let tag = shot.scrollTo {
            let scroll = try render.tags.scroll(to: tag)
            if scroll > 0 {
                render = try HomeRender.draw(name, shot.state(), fontScale: shot.fontScale, screen: screen, scroll: scroll, shieldOpen: shot.shieldOpen)
            }
        }
        return try await GoldenDifference.between(shot.golden, golden: golden, render: render.image)
    }

    /// Holds `shot` to its golden.
    static func check(_ shot: HomeShot, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let difference = try await compare(shot)
        #expect(
            difference.apart < shot.limit,
            "\(shot.golden): \(difference.apart * 100)% of pixels differ from the Android golden beyond a \(GoldenPixels.shift)px shift",
            sourceLocation: sourceLocation
        )
    }
}

/// Home in Daybreak (`Main.dc.html`, `A2-Home-6.dc.html`, `A18-Parts.dc.html`) at 412 × 915pt,
/// font scale 1.0 and 2.0, held to the Android goldens `app/src/test/screenshots/home_*`.
@MainActor
struct HomeScreenshotTests {
    nonisolated static let shots: [HomeShot] = [
        HomeShot(golden: "home_0of2_font1.0", fontScale: 1) { HomeFixtures.state(total: 2, done: 0) },
        HomeShot(golden: "home_0of2_font2.0", fontScale: 2) { HomeFixtures.state(total: 2, done: 0) },
        HomeShot(golden: "home_1of2_font1.0", fontScale: 1) { HomeFixtures.state(total: 2, done: 1) },
        HomeShot(golden: "home_2of2_font1.0", fontScale: 1) { HomeFixtures.state(total: 2, done: 2) },
        HomeShot(golden: "home_2of2_font2.0", fontScale: 2) { HomeFixtures.state(total: 2, done: 2) },
        HomeShot(golden: "home_2of6_font1.0", fontScale: 1) { HomeFixtures.state(total: 6, done: 2) },
        HomeShot(golden: "home_2of6_font2.0", fontScale: 2) { HomeFixtures.state(total: 6, done: 2) },
        HomeShot(golden: "home_6of6_font1.0", fontScale: 1) { HomeFixtures.state(total: 6, done: 6) },
        HomeShot(golden: "home_0of10_font1.0", fontScale: 1) { HomeFixtures.state(total: 10, done: 0) },
        // "Lock is off" names Screen Time access where Android names usage access, so its words differ.
        HomeShot(golden: "home_lock_off_font1.0", fontScale: 1, limit: 0.004) { HomeFixtures.state(total: 2, done: 0, lockOff: true) },
        HomeShot(golden: "home_past_give_up_font1.0", fontScale: 1) { HomeFixtures.state(total: 2, done: 1, late: 1, pastDue: true) },
        HomeShot(golden: "home_past_give_up_font2.0", fontScale: 2) { HomeFixtures.state(total: 2, done: 1, late: 1, pastDue: true) },
        HomeShot(golden: "home_no_habits_font1.0", fontScale: 1, limit: 0.003) { HomeFixtures.state(total: 0, done: 0) },
        // "Apps lock until it is done / each day." on Android; Core Text sets the line a little wider
        // and takes "done" down to the second line (KeptUI's `AddRow`).
        HomeShot(golden: "home_no_habits_font2.0", fontScale: 2, limit: 0.006) { HomeFixtures.state(total: 0, done: 0) },
        HomeShot(golden: "home_shield_used_font1.0", fontScale: 1) { HomeFixtures.state(total: 2, done: 0, shieldReady: false, week: HomeFixtures.everyDayKind()) },
        HomeShot(golden: "home_shield_used_font2.0", fontScale: 2) { HomeFixtures.state(total: 2, done: 0, shieldReady: false, week: HomeFixtures.everyDayKind()) },
        // The same words again; at font 2.0 they take a line more than Android's, which moves the rest down.
        HomeShot(golden: "home_first_landing_font1.0", fontScale: 1, limit: 0.004) { HomeFixtures.state(total: 3, done: 0, lockOff: true, firstLanding: true) },
        HomeShot(golden: "home_first_landing_font2.0", fontScale: 2, limit: 0.05) { HomeFixtures.state(total: 3, done: 0, lockOff: true, firstLanding: true) },
        HomeShot(golden: "home_shield_open_font1.0", fontScale: 1, shieldOpen: true) { HomeFixtures.state(total: 2, done: 1) },
        HomeShot(golden: "home_shield_open_compact_font1.0", fontScale: 1, shieldOpen: true) { HomeFixtures.state(total: 6, done: 2) },
    ]

    @Test(arguments: shots)
    func matchesTheAndroidGolden(_ shot: HomeShot) async throws {
        try await HomeGolden.check(shot)
    }

    /// Home under real system bars, which the goldens are taken without: the reference phone's
    /// capture `docs/ios/phase0/shots/home_seeded_0of2.png` (1080 × 2400, a 136px status bar and a
    /// 63px navigation bar). The sky runs under the status bar, the hill and everything on it sit
    /// that much lower, and the tab bar stands clear of the bar at the bottom. What differs is
    /// what a render cannot have: the status bar's icons, the gesture handle, and Sprig dozing.
    /// No Kotlin test behind this one.
    @Test func withSystemBarsItMatchesThePhoneCapture() async throws {
        let capture = try #require(Goldens.shot("home_seeded_0of2"), "missing the phone capture")
        // The capture was taken on a Tuesday.
        let tuesday = LocalDate.of(2026, 11, 24)
        var s = HomeFixtures.state(total: 2, done: 0)
        s.date = tuesday
        s.lastSeven = stride(from: 6, through: 0, by: -1).map { back in
            let d = tuesday.minusDays(back)
            let record: DayRecordEntity? = switch back {
            case 0: nil
            case 5: DayRecordEntity(date: d.description, shieldConsumed: true, finalized: true)
            default: DayRecordEntity(date: d.description, countedForStreak: true, finalized: true)
            }
            return (d, record)
        }
        let screen = Screen(width: capture.width, height: capture.height)
        let bars = WindowInsets(statusBars: 136 / Goldens.density, navigationBars: 63 / Goldens.density)
        let name = "ios_home_with_system_bars"
        try Shot.page(name, width: screen.widthPoints, height: screen.heightPoints) {
            HomeFrame(s: s).environment(\.windowInsets, bars)
        }
        let source = try #require(CGImageSourceCreateWithURL(Render.directory.appendingPathComponent("\(name).png") as CFURL, nil))
        let render = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let difference = try await GoldenDifference.between("home_with_system_bars", golden: capture, render: render)
        #expect(difference.apart < 0.006, "\(difference.apart * 100)% of pixels differ from the phone capture beyond a \(GoldenPixels.shift)px shift")
    }
}
