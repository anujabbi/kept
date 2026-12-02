// Port of feature/celebration/MomentsScreenshotTest.kt.

import CoreGraphics
import ImageIO
import KeptCore
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// "Sprig evolves" (`A17-Evolve`) at 412 × 915pt, font scale 1.0 and 2.0: the evolution for every
/// form, and one frame with motion on, held to the Android goldens
/// `app/src/test/screenshots/evolve_*`. The "Promise kept" goldens (`celebrate_*`) are held by
/// KeptUI's own `MomentsRenderTests`, where that moment lives.
@MainActor
struct MomentsScreenshotTests {
    nonisolated static let shots: [EvolveShot] = [
        .evolve(.bud, 1),
        .evolve(.bloom, 1),
        .evolve(.thicket, 1),
        .evolve(.grove, 1),
        // "…and a beard. Next / up is Celestial…" on Android. Core Text sets this 17pt line about 2%
        // wider than Android does at 420dpi, so "Next" goes down to the second line.
        .evolve(.ancient, 1, limit: 0.004),
        .evolve(.ancient, 2),
        .evolve(.celestial, 1),
        .evolve(.celestial, 2),
        // One frame of the motion (reduce motion off): Sprig mid-pop, the ring growing, petals falling.
        EvolveShot(golden: "evolve_moving_font1.0", form: .thicket, daysKept: 14, fontScale: 1, frozenAtMs: 1_000),
    ]

    @Test(arguments: shots)
    func matchesTheAndroidGolden(_ shot: EvolveShot) async throws {
        try await EvolveRender.check(shot)
    }

    /// "Sprig evolves" under real system bars, which the goldens are taken without: the reference
    /// phone's capture `docs/ios/phase0/shots/evolve.png` (1080 × 2400, a 136px status bar and a
    /// 63px navigation bar). The words start 72pt under the status bar and the buttons end 28pt
    /// above the bar at the bottom. What differs is what a render cannot have: the status bar's
    /// icons, the gesture handle, and Sprig mid-sway. No Kotlin test behind this one.
    @Test func withSystemBarsItMatchesThePhoneCapture() async throws {
        let capture = try #require(Goldens.shot("evolve"), "missing the phone capture")
        let screen = Screen(width: capture.width, height: capture.height)
        let bars = WindowInsets(statusBars: 136 / Goldens.density, navigationBars: 63 / Goldens.density)
        let name = "ios_evolve_with_system_bars"
        try Shot.page(name, width: screen.widthPoints, height: screen.heightPoints) {
            SprigEvolvesContent(form: .thicket, daysKept: 14, onShare: {}, onCarryOn: {}).environment(\.windowInsets, bars)
        }
        let source = try #require(CGImageSourceCreateWithURL(Render.directory.appendingPathComponent("\(name).png") as CFURL, nil))
        let render = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let difference = try await GoldenDifference.between("evolve_with_system_bars", golden: capture, render: render)
        #expect(difference.apart < 0.012, "\(difference.apart * 100)% of pixels differ from the phone capture beyond a \(GoldenPixels.shift)px shift")
    }

    @Test func headlinesKeepWordsWhole() throws {
        try assertEvolveHeadlinesKeepWordsWhole(screen: .phone)
    }
}
