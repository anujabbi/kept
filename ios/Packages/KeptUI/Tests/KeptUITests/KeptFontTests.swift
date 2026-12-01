import CoreText
import Testing
@testable import KeptUI

struct KeptFontTests {
    @Test(arguments: KeptFont.allCases)
    func everyCutIsInTheBundle(cut: KeptFont) {
        #expect(cut.isBundled)
    }

    /// The five files share one PostScript name, so a loader that went by name would hand back the
    /// same cut five times. Each cut draws "H" at its own width; five widths means five real cuts.
    @Test func cutsAreFiveDifferentFonts() {
        let widths = KeptFont.allCases.map { cut -> Int in
            let font = cut.ctFont(size: 1000)
            var glyph = CGGlyph(0)
            var character = UniChar(0x48)  // "H"
            CTFontGetGlyphsForCharacters(font, &character, &glyph, 1)
            return Int(CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, nil, 1).rounded())
        }
        #expect(Set(widths).count == KeptFont.allCases.count)
    }
}
