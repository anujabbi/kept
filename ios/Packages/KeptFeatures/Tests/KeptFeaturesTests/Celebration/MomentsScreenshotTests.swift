// Port of feature/celebration/MomentsScreenshotTest.kt.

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

    @Test func headlinesKeepWordsWhole() throws {
        try assertEvolveHeadlinesKeepWordsWhole(screen: .phone)
    }
}
