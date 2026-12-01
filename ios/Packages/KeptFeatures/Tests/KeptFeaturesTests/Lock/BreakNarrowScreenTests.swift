import KeptCore
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// Break the lock in Daybreak (`A4-Break.dc.html`, `A4-Break-last.dc.html`) at 360 × 640, font
/// scale 1.0 and 2.0: at 60s and the last resort, each held to its Android golden
/// (`app/src/test/screenshots/break_360_*`).
@MainActor
struct BreakNarrowScreenTests {
    nonisolated static let cases = [
        BreakScreenshotTests.Case(golden: "break_360_60s_font1.0", left: 60, limit: 0.03),
        BreakScreenshotTests.Case(golden: "break_360_60s_font2.0", left: 60, limit: 0.06),
        BreakScreenshotTests.Case(golden: "break_360_last_font1.0", lastResort: true, left: 60, limit: 0.04),
        BreakScreenshotTests.Case(golden: "break_360_last_font2.0", lastResort: true, left: 60, limit: 0.06),
    ]

    @Test(arguments: cases)
    func matchesTheAndroidGolden(_ c: BreakScreenshotTests.Case) throws { try BreakScreenshotTests.check(c) }

    @Test func everyStateFits() throws {
        try expectBreakFits(width: 360, height: 640)
    }

    /// At 360 × 640 the sky comes up and Sprig shrinks; what is left scrolls a little above the
    /// fixed buttons, and the clock can be scrolled to.
    @Test func smallScreenScrollsMinimally() throws {
        let body = try breakScrollRange(width: 360, height: 640)
        #expect(body.range <= 16, "the body scrolls \(body.range)")
        // "What it costs" and its rows show without scrolling.
        #expect(body.costs <= body.viewport, "the costs are under the buttons")
    }
}
