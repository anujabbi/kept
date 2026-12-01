import KeptCore
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// Break the lock in Daybreak (`A4-Break.dc.html`, `A4-Break-last.dc.html`) at 412 × 915, font
/// scale 1.0 and 2.0: at 60s, at 0s, and the last resort, each held to its Android golden
/// (`app/src/test/screenshots/break_*`). Nothing on this page differs on iPhone.
@MainActor
struct BreakScreenshotTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let golden: String
        var lastResort = false
        let left: Int
        /// The most pixels that may be clearly apart: the edges of the letters, which Android's
        /// renderer and Core Text do not draw alike, more of them at a large font.
        let limit: Double

        var testDescription: String { golden }
    }

    nonisolated static let cases = [
        Case(golden: "break_60s_font1.0", left: 60, limit: 0.025),
        Case(golden: "break_60s_font2.0", left: 60, limit: 0.04),
        Case(golden: "break_0s_font1.0", left: 0, limit: 0.025),
        Case(golden: "break_0s_font2.0", left: 0, limit: 0.04),
        // The callout's words set a little wider than on Android and take a second line at this
        // width, which moves the line under it and the clock.
        Case(golden: "break_last_font1.0", lastResort: true, left: 60, limit: 0.045),
        Case(golden: "break_last_font2.0", lastResort: true, left: 60, limit: 0.055),
    ]

    static func check(_ c: Case) throws {
        let state = c.lastResort ? BreakFixtures.lastResort : BreakFixtures.normal
        let result = try LockShots.against(c.golden) { BreakLockScreen(state: state, secondsLeft: c.left, onCancel: {}, onConfirm: {}) }
        print("SHARE \(c.golden) \(result.share)")
        #expect(result.share < c.limit, "\(c.golden): \(result.share * 100)% of pixels differ from the Android golden")
        // The sky, with the headline, Sprig and the bubble, is the same on every one of them.
        let sky = LockShots.share(result.golden, result.mine, rows: 0..<(c.golden.contains("_360_") ? 200 : 320))
        #expect(sky < (c.golden.hasSuffix("font2.0") ? 0.025 : 0.012), "\(c.golden): \(sky * 100)% of the sky differs")
    }

    @Test(arguments: cases)
    func matchesTheAndroidGolden(_ c: Case) throws { try Self.check(c) }

    @Test func everyStateFits() throws {
        try expectBreakFits(width: Shot.width, height: Shot.height)
    }

    /// At font 1.0 the whole screen fits: nothing scrolls, the clock sits above the buttons.
    @Test func nothingScrollsAtFont1() throws {
        #expect(try breakScrollRange(width: Shot.width, height: Shot.height).range <= 0.5, "the body scrolls")
    }
}
