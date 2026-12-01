import Testing
@testable import KeptFeatures

/// Your promises (#236) at 360 × 640, font scale 1.0 and 2.0, laid beside the goldens
/// `app/src/test/screenshots/promises_360_*`. Also checks every state fits
/// (`PromisesShots.everyStateFits`).
@MainActor
struct PromisesNarrowScreenTests {
    private let shots = PromisesShots.narrow

    @Test func list() throws { try shots.shot("list", 1) }
    @Test func listFont2() throws { try shots.shot("list", 2) }

    @Test func everyStateFits() { shots.everyStateFits() }
}
