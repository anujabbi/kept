import Testing
@testable import KeptFeatures

/// Your promises (#236) at 412 × 915, font scale 1.0 and 2.0: the mockup's six, top and end,
/// and both sides full. Each is drawn and laid beside the golden
/// `app/src/test/screenshots/promises_*`. Also checks every state fits (`PromisesShots.everyStateFits`).
@MainActor
struct PromisesScreenshotTests {
    private let shots = PromisesShots.wide

    @Test func list() throws { try shots.shot("list", 1) }
    @Test func listFont2() throws { try shots.shot("list", 2) }
    @Test func listEnd() throws { try shots.shotEnd("list", 1) }
    @Test func listEndFont2() throws { try shots.shotEnd("list", 2) }
    @Test func fullEnd() throws { try shots.shotEnd("full", 1) }

    @Test func everyStateFits() { shots.everyStateFits() }
}
