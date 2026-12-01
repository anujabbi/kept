import CoreText
import KeptUI

// Android measures in whole pixels, and a few screens size one thing from the measured height of
// another (Home's hill from its headline, a moment's Sprig from its words). To come out as on an
// Android screen of the same density, the same sums are done here on this screen's pixel grid.
// No Kotlin file behind this one: Compose does it inside its layout.

/// A screen's pixel grid: `scale` pixels to the point (`@Environment(\.displayScale)`).
struct PixelGrid {
    let scale: Double
    let fontScale: Double

    /// Android's `roundToPx()`.
    func px(_ points: Double) -> Int { Int((points * scale).rounded()) }

    /// A layout length on the pixel grid. With 2 or 3 pixels to the point it changes nothing.
    func snap(_ points: Double) -> Double { Double(px(points)) / scale }

    /// Pixels as points, exactly.
    func points(_ px: Int) -> Double { Double(px) / scale }

    /// The whole points `px` pixels reach into: Android's `toDp().value.toInt()`.
    func wholeDp(_ px: Int) -> Int { Int((Double(px) / scale + 0.0001).rounded(.down)) }

    /// The whole points that hold `px` pixels: `ceil(toDp())`.
    func ceilDp(_ px: Int) -> Int { Int((Double(px) / scale - 0.001).rounded(.up)) }

    /// How many lines `text` takes in a column `width` points wide (nil: one line).
    func lines(_ text: String, _ style: KeptTextStyle, width: Double?) -> Int {
        let font = style.ctFont(fontScale: fontScale)
        let one = CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font)
        let height = style.measure(text: text, width: width, fontScale: fontScale).height
        return 1 + Int(((height - one) / style.scaledLineHeight(fontScale: fontScale)).rounded())
    }

    /// The height of `text` in a column `width` points wide, in pixels as Android measures it: the
    /// font's ascent and descent, each rounded, and between two lines the line height, rounded up.
    func heightPx(_ text: String, _ style: KeptTextStyle, width: Double?) -> Int {
        let font = style.ctFont(fontScale: fontScale)
        let linePx = Int((style.scaledLineHeight(fontScale: fontScale) * scale - 0.001).rounded(.up))
        return px(CTFontGetAscent(font)) + px(CTFontGetDescent(font) + CTFontGetLeading(font)) + (lines(text, style, width: width) - 1) * linePx
    }
}

extension PixelGrid {
    /// A grid for lengths alone, where no text is measured.
    init(scale: Double) {
        self.init(scale: scale, fontScale: 1)
    }
}
