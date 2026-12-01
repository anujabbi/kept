import Testing
@testable import KeptFeatures

/// Break the lock at 390 × 844, the design's own size. It takes the same layout branch as
/// 412 × 915, so the goldens live there (`break_*`); this checks that Sprig clears the text and
/// sits behind the hill, that the clock never clips and that both buttons are whole, in every state.
@MainActor
struct BreakMidScreenTests {
    @Test func everyStateFits() throws {
        try expectBreakFits(width: 390, height: 844)
    }

    /// At font 1.0 the whole screen fits: nothing scrolls, the clock sits above the buttons.
    @Test func nothingScrollsAtFont1() throws {
        #expect(try breakScrollRange(width: 390, height: 844).range <= 0.5, "the body scrolls")
    }
}
