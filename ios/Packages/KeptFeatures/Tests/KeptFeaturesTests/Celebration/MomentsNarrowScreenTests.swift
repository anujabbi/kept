// Port of feature/celebration/MomentsNarrowScreenTest.kt.

import KeptCore
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// "Sprig evolves" (`A17-Evolve`) at 360 × 640pt, font scale 1.0 and 2.0, held to the Android
/// goldens `app/src/test/screenshots/evolve_360_*`. The "Promise kept" goldens at this size
/// (`celebrate_360_*`) are held by KeptUI's own `MomentsRenderTests`.
@MainActor
struct MomentsNarrowScreenTests {
    nonisolated static let shots: [EvolveShot] = [
        // The outfit line fits two lines on Android with a pixel or two to spare. Core Text sets it
        // about 2% wider, so here it takes three and Sprig gives up the height. No iPhone is this narrow.
        .evolve(.ancient, 1, prefix: "_360", limit: 0.08),
        .evolve(.ancient, 2, prefix: "_360"),
        .evolve(.celestial, 1, prefix: "_360"),
        .evolve(.celestial, 2, prefix: "_360"),
    ]

    @Test(arguments: shots)
    func matchesTheAndroidGolden(_ shot: EvolveShot) async throws {
        try await EvolveRender.check(shot)
    }

    @Test func headlinesKeepWordsWhole() throws {
        try assertEvolveHeadlinesKeepWordsWhole(screen: .narrow)
    }
}
