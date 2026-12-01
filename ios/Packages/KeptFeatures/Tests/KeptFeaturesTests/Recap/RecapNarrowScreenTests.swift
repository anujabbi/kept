// Port of feature/recap/RecapNarrowScreenTest.kt.

import SwiftUI
import Testing
@testable import KeptFeatures

/// The recap in Daybreak (`A5-Recap.dc.html` and its `-slipped`, `-shield`, `-lockoff`, `-late`,
/// `-writtenoff` wrappers) at 360 × 640pt, font scale 1.0 and 2.0: all six outcomes and the
/// final form, each laid over its golden `app/src/test/screenshots/recap_360_*`.
@MainActor
struct RecapNarrowScreenTests {
    /// What is left is the edge of every letter and shape (the two renderers smooth edges
    /// differently) and, at font 2.0, text a little wider than Android's. A part in the wrong
    /// place, or a line broken somewhere else, costs several times this.
    private func shot(_ name: String, _ fontScale: Double, _ s: RecapUi) throws {
        let golden = "recap_360_\(name)_font\(fontScale)"
        let result = try PageGolden.compare(golden, fontScale: fontScale) { RecapContent(s: s, onClose: {}) }
        #expect(result.share < (fontScale > 1 ? 0.035 : 0.02), "\(golden): \(result.share * 100)% of pixels apart")
    }

    @Test func kept() throws { try shot("kept", 1, RecapFixtures.kept) }
    @Test func keptFont2() throws { try shot("kept", 2, RecapFixtures.kept) }
    @Test func lockOff() throws { try shot("lockoff", 1, RecapFixtures.lockOff) }
    @Test func lockOffFont2() throws { try shot("lockoff", 2, RecapFixtures.lockOff) }
    @Test func slipped() throws { try shot("slipped", 1, RecapFixtures.slipped) }
    @Test func slippedFont2() throws { try shot("slipped", 2, RecapFixtures.slipped) }
    @Test func writtenOff() throws { try shot("writtenoff", 1, RecapFixtures.writtenOff) }
    @Test func writtenOffFont2() throws { try shot("writtenoff", 2, RecapFixtures.writtenOff) }
    @Test func finalForm() throws { try shot("final", 1, RecapFixtures.final) }
    @Test func finalFormFont2() throws { try shot("final", 2, RecapFixtures.final) }

    @Test func everyStateFits() throws {
        try RecapFits.assertRecapFits(RecapFits.screen(360, 640))
    }

    /// At 360 × 640 the crest comes up, Sprig shrinks and the page is compact, so nothing scrolls at font 1.0.
    @Test func scrollAtFont1() throws {
        for (name, ui) in RecapFixtures.all {
            let range = try RecapFits.recapScrollDp(ui, fontScale: 1, screen: RecapFits.screen(360, 640))
            #expect(range <= 0.5, "\(name) scrolls \(range)pt")
        }
    }
}
