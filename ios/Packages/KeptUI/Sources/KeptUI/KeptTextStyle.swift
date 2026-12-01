import CoreGraphics
import CoreText
import Foundation
import SwiftUI
import os

// The text style the Android app's `TextStyle` values port to, and the one modifier that applies
// it: `Text("…").keptTextStyle(DaybreakType.headline)`. The type scale itself is in `Theme.swift`.

/// A font weight, by the names the Android source uses (`FontWeight.SemiBold` → `.semiBold`).
public enum FontWeight: Int, CaseIterable, Sendable, Comparable {
    case thin = 100
    case extraLight = 200
    case light = 300
    case normal = 400
    case medium = 500
    case semiBold = 600
    case bold = 700
    case extraBold = 800
    case black = 900

    public static func < (a: FontWeight, b: FontWeight) -> Bool { a.rawValue < b.rawValue }
}

/// A font family: the cuts KEPT bundles for it, by weight.
public struct FontFamily: Equatable, Sendable {
    public let fonts: [FontWeight: KeptFont]

    public init(_ fonts: [FontWeight: KeptFont]) {
        precondition(!fonts.isEmpty)
        self.fonts = fonts
    }

    /// The bundled cut for `weight`, picked as Android (and CSS) match a weight a family lacks:
    /// from 400 to 500 the next heavier cut up to 500 first, then lighter, then heavier; below 400
    /// lighter first; above 500 heavier first.
    public func cut(_ weight: FontWeight) -> KeptFont {
        if let exact = fonts[weight] { return exact }
        let have = fonts.keys.sorted()
        let lighter = have.filter { $0 < weight }.reversed()
        let heavier = have.filter { $0 > weight }
        let order: [FontWeight]
        switch weight.rawValue {
        case 400...500:
            order = heavier.filter { $0.rawValue <= 500 } + lighter + heavier.filter { $0.rawValue > 500 }
        case ..<400:
            order = lighter + heavier
        default:
            order = heavier + lighter
        }
        // `fonts` is never empty, so `order` has a first element whenever there is no exact match.
        return order.first.flatMap { fonts[$0] } ?? .medium
    }
}

/// Letter spacing as the Android styles give it: `(-0.03).em` (a share of the font size, so it
/// shrinks with a fitted headline) or `(-0.5).sp` (fixed).
public enum LetterSpacing: Equatable, Sendable {
    case em(Double)
    case sp(Double)
}

/// One text style: family, size, line height, weight, letter spacing and font features, with the
/// same fields and `copy` as the Android `TextStyle`. Sizes are in sp, which are points here
/// (times `EnvironmentValues.keptFontScale`, 1 unless the app sets it).
///
/// Apply it with `keptTextStyle(_:)`. Colour, alignment, line limit and decoration are not part of
/// the style; use the SwiftUI modifiers.
public struct KeptTextStyle: Equatable, Sendable {
    public var fontFamily: FontFamily
    public var fontSize: Double
    public var lineHeight: Double
    public var fontWeight: FontWeight
    public var letterSpacing: LetterSpacing
    /// OpenType feature tags separated by commas, as CSS `font-feature-settings` (`"tnum"`).
    public var fontFeatureSettings: String?

    public init(
        fontFamily: FontFamily,
        fontSize: Double,
        lineHeight: Double,
        fontWeight: FontWeight,
        letterSpacing: LetterSpacing = .sp(0),
        fontFeatureSettings: String? = nil
    ) {
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.lineHeight = lineHeight
        self.fontWeight = fontWeight
        self.letterSpacing = letterSpacing
        self.fontFeatureSettings = fontFeatureSettings
    }

    /// This style with the given fields replaced.
    public func copy(
        fontFamily: FontFamily? = nil,
        fontSize: Double? = nil,
        lineHeight: Double? = nil,
        fontWeight: FontWeight? = nil,
        letterSpacing: LetterSpacing? = nil,
        fontFeatureSettings: String? = nil
    ) -> KeptTextStyle {
        KeptTextStyle(
            fontFamily: fontFamily ?? self.fontFamily,
            fontSize: fontSize ?? self.fontSize,
            lineHeight: lineHeight ?? self.lineHeight,
            fontWeight: fontWeight ?? self.fontWeight,
            letterSpacing: letterSpacing ?? self.letterSpacing,
            fontFeatureSettings: fontFeatureSettings ?? self.fontFeatureSettings
        )
    }

    /// The bundled cut this style draws with.
    public var cut: KeptFont { fontFamily.cut(fontWeight) }

    /// The space added after each character, in points.
    public func tracking(fontScale: Double = 1) -> Double {
        switch letterSpacing {
        case .em(let em): em * fontSize * fontScale
        case .sp(let sp): sp * fontScale
        }
    }

    /// The font at this style's size, with its features (tabular figures for `"tnum"`) switched on.
    /// Its line metrics are the font's own; `keptTextStyle(_:)` is what sets the line height.
    public func ctFont(fontScale: Double = 1) -> CTFont {
        KeptFontMetrics.withFeatures(cut.ctFont(size: fontSize * fontScale), featureTags)
    }

    public func font(fontScale: Double = 1) -> Font { Font(ctFont(fontScale: fontScale)) }

    /// The width of `text` on one line in this style, tracking included.
    public func width(text: String, fontScale: Double = 1) -> Double {
        let attributes: [CFString: Any] = [kCTFontAttributeName: ctFont(fontScale: fontScale), kCTKernAttributeName: tracking(fontScale: fontScale)]
        guard let attributed = CFAttributedStringCreate(nil, text as CFString, attributes as CFDictionary) else { return 0 }
        return CTLineGetTypographicBounds(CTLineCreateWithAttributedString(attributed), nil, nil, nil)
    }

    var featureTags: [String] {
        (fontFeatureSettings ?? "").split(separator: ",").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"'")) }.filter { $0.count == 4 }
    }
}

extension EnvironmentValues {
    /// Android's font scale: every sp value (font size, line height, sp letter spacing) is
    /// multiplied by it. 1 unless the app or a test sets it.
    @Entry public var keptFontScale: Double = 1
}

extension View {
    /// Applies a text style: the font cut and size, the tracking and the line height, and nothing else.
    ///
    /// The text is laid out as Android lays it out: the first baseline sits the font's ascent
    /// below the top, baselines are `lineHeight` apart, and the box ends the font's descent below
    /// the last baseline. So a one-line text is the font's natural height (1.2 × the size for
    /// Bricolage Grotesque) whatever the line height, as on Android.
    ///
    /// Put it on the `Text` itself. On a container it still sets the font, tracking and line
    /// spacing of the texts inside, but a style whose lines are tighter than the font's natural
    /// height (the display styles) pads the view it is put on.
    public func keptTextStyle(_ style: KeptTextStyle) -> some View {
        modifier(KeptTextStyleModifier(style: style, engine: nil))
    }

    /// For tests: the same style, forced through one line-height engine.
    func keptTextStyle(_ style: KeptTextStyle, engine: LineHeightEngine) -> some View {
        modifier(KeptTextStyleModifier(style: style, engine: engine))
    }
}

/// How a line height tighter than the font's natural one is made. Line heights at or above the
/// natural one need neither: they are plain line spacing.
enum LineHeightEngine: Sendable {
    /// SwiftUI's `lineHeight(.exact(points:))`, iOS 26 and macOS 26 on.
    case lineHeightModifier
    /// A copy of the font file whose ascent and descent add up to the line height. Every iOS.
    case tightMetrics

    static var current: LineHeightEngine {
        if #available(iOS 26, macOS 26, *) { .lineHeightModifier } else { .tightMetrics }
    }
}

/// What `keptTextStyle(_:)` sets for one style at one font scale.
struct TextLayoutPlan {
    var font: CTFont
    var tracking: Double
    /// Extra space between lines.
    var lineSpacing: Double = 0
    /// The value for `lineHeight(.exact(points:))`, when that engine makes a tight line height.
    var exactLineHeight: Double?
    /// Padding that turns the text's own box into Android's (may be negative).
    var top: Double = 0
    var bottom: Double = 0

    init(_ style: KeptTextStyle, fontScale: Double, engine: LineHeightEngine) {
        let size = style.fontSize * fontScale
        let lineHeight = style.lineHeight * fontScale
        let natural = style.ctFont(fontScale: fontScale)
        let ascent = CTFontGetAscent(natural)
        let descent = CTFontGetDescent(natural) + CTFontGetLeading(natural)
        font = natural
        tracking = style.tracking(fontScale: fontScale)
        guard size > 0, lineHeight > 0 else { return }

        // The line SwiftUI makes of the font as it is. Line spacing can only add to it.
        let lineAscent = Self.laidOut(ascent)
        let lineDescent = Self.laidOut(descent)
        if lineHeight >= lineAscent + lineDescent - 0.01 {
            lineSpacing = max(0, lineHeight - lineAscent - lineDescent)
            top = ascent - lineAscent
            bottom = descent - lineDescent
            return
        }
        switch engine {
        case .lineHeightModifier:
            // With an exact line height SwiftUI puts the first baseline one font size below the
            // top and makes the box `lines × lineHeight` tall (measured; `TextStyleTests`).
            exactLineHeight = lineHeight
            top = ascent - size
            bottom = descent - (lineHeight - size)
        case .tightMetrics:
            guard let tight = KeptFontMetrics.tight(style.cut, lineHeightEm: lineHeight / size, wholePointsAt: Self.roundsLineMetrics ? size : nil) else { return }
            font = KeptFontMetrics.withFeatures(CTFontCreateWithGraphicsFont(tight.font, size, nil, nil), style.featureTags)
            let tightAscent = Self.laidOut(tight.ascentEm * size)
            let tightDescent = Self.laidOut(tight.descentEm * size)
            lineSpacing = max(0, lineHeight - tightAscent - tightDescent)
            top = ascent - tightAscent
            bottom = descent - tightDescent
        }
    }

    /// On a Mac, SwiftUI lays text out with the font's ascent and descent each rounded to a whole
    /// point; on iOS it uses them as they are (measured on both; `TextStyleTests` holds either way).
    /// The plan allows for it, so a render made on a Mac has the lines where an iPhone puts them.
    static var roundsLineMetrics: Bool {
        #if os(macOS)
        true
        #else
        false
        #endif
    }

    private static func laidOut(_ metric: Double) -> Double { roundsLineMetrics ? metric.rounded() : metric }
}

struct KeptTextStyleModifier: ViewModifier {
    let style: KeptTextStyle
    let engine: LineHeightEngine?
    @Environment(\.keptFontScale) private var fontScale

    func body(content: Content) -> some View {
        let plan = TextLayoutPlan(style, fontScale: fontScale, engine: engine ?? .current)
        let styled = content.font(Font(plan.font)).tracking(plan.tracking).lineSpacing(plan.lineSpacing)
        if #available(iOS 26, macOS 26, *) {
            // Always set, so a style inside a container never inherits the container's line height.
            styled.lineHeight(plan.exactLineHeight.map { .exact(points: $0) })
                .padding(.top, plan.top).padding(.bottom, plan.bottom)
        } else {
            styled.padding(.top, plan.top).padding(.bottom, plan.bottom)
        }
    }
}

/// Fonts made from the bundled cuts: with OpenType features switched on, and with tightened line
/// metrics.
enum KeptFontMetrics {
    static func withFeatures(_ font: CTFont, _ tags: [String]) -> CTFont {
        guard !tags.isEmpty else { return font }
        let settings = tags.map { [kCTFontOpenTypeFeatureTag: $0 as CFString, kCTFontOpenTypeFeatureValue: 1 as CFNumber] as CFDictionary }
        let descriptor = CTFontDescriptorCreateWithAttributes([kCTFontFeatureSettingsAttribute: settings as CFArray] as CFDictionary)
        return CTFontCreateCopyWithAttributes(font, 0, nil, descriptor)
    }

    /// `CGFont` is immutable once created, so handing a cached one to any thread is safe.
    struct Tight: @unchecked Sendable {
        let font: CGFont
        let ascentEm: Double
        let descentEm: Double
    }

    /// The cut with its ascent and descent rewritten to add up to `lineHeightEm`, so text set in
    /// it has that line height on every iOS. Nil when the font file cannot be read.
    ///
    /// SwiftUI takes a line's height from the font and will not go below it (`lineSpacing` ignores
    /// negative values), so the font is what has to change. Only the `hhea` and `OS/2` line
    /// metrics are rewritten, in a copy of the file held in memory; the glyphs are untouched.
    /// What is taken off comes out of the empty room above the ascenders and below the
    /// descenders, in proportion, so letters stay inside the line box down to a line height of
    /// about 0.94 em.
    ///
    /// `wholePointsAt` is the font size where line metrics are rounded to whole points (a Mac):
    /// the two are then taken down to whole points at that size, and the caller makes up the
    /// rest of the line height as line spacing.
    static func tight(_ cut: KeptFont, lineHeightEm: Double, wholePointsAt size: Double? = nil) -> Tight? {
        let key = Key(cut: cut, lineHeightUnits: Int((lineHeightEm * 1000).rounded()), wholePointsAt: size)
        return cache.withLock { fonts -> Tight? in
            if let hit = fonts[key] { return hit }
            guard let made = make(key) else { return nil }
            fonts[key] = made
            return made
        }
    }

    private struct Key: Hashable {
        let cut: KeptFont
        /// The line height in thousandths of an em.
        let lineHeightUnits: Int
        let wholePointsAt: Double?
    }

    private static let cache = OSAllocatedUnfairLock(initialState: [Key: Tight]())

    /// How far Bricolage Grotesque's tallest plain letter (j's dot, 743 of 1000 units) and
    /// deepest descender (j, 194) reach, and the font's own ascent and descent around them.
    private static let inkAscentEm = 0.743
    private static let inkDescentEm = 0.194

    private static func make(_ key: Key) -> Tight? {
        guard let url = Bundle.module.url(forResource: key.cut.rawValue, withExtension: "ttf"),
              let data = try? Data(contentsOf: url) else { return nil }
        var bytes = [UInt8](data)
        func u16(_ offset: Int) -> Int { Int(bytes[offset]) << 8 | Int(bytes[offset + 1]) }
        func u32(_ offset: Int) -> Int { u16(offset) << 16 | u16(offset + 2) }
        func i16(_ offset: Int) -> Int { Int(Int16(bitPattern: UInt16(u16(offset)))) }
        func put(_ value: Int, at offset: Int) {
            let word = UInt16(bitPattern: Int16(clamping: value))
            bytes[offset] = UInt8(word >> 8)
            bytes[offset + 1] = UInt8(word & 0xFF)
        }
        guard bytes.count > 12 else { return nil }
        var tables: [String: Int] = [:]
        for index in 0..<u16(4) {
            let record = 12 + 16 * index
            guard record + 16 <= bytes.count else { return nil }
            tables[String(decoding: bytes[record..<record + 4], as: UTF8.self)] = u32(record + 8)
        }
        guard let head = tables["head"], let hhea = tables["hhea"], head + 20 <= bytes.count, hhea + 10 <= bytes.count else { return nil }
        let unitsPerEm = Double(u16(head + 18))
        guard unitsPerEm > 0 else { return nil }
        let ascentEm = Double(i16(hhea + 4)) / unitsPerEm
        let descentEm = -Double(i16(hhea + 6)) / unitsPerEm
        let lineHeightEm = Double(key.lineHeightUnits) / 1000

        // Take the cut from the room above the letters and the room below them, in proportion.
        let roomAbove = max(0, ascentEm - inkAscentEm)
        let roomBelow = max(0, descentEm - inkDescentEm)
        let cut = max(0, ascentEm + descentEm - lineHeightEm)
        let share = roomAbove + roomBelow > 0 ? roomAbove / (roomAbove + roomBelow) : 0.5
        var newAscent = Int(((ascentEm - cut * share) * unitsPerEm).rounded())
        var newDescent = max(0, Int((lineHeightEm * unitsPerEm).rounded()) - newAscent)
        if let size = key.wholePointsAt, size > 0 {
            let ascentPoints = (Double(newAscent) / unitsPerEm * size + 0.001).rounded(.down)
            let descentPoints = max(0, (lineHeightEm * size - ascentPoints + 0.001).rounded(.down))
            newAscent = Int((ascentPoints / size * unitsPerEm).rounded())
            newDescent = Int((descentPoints / size * unitsPerEm).rounded())
        }

        put(newAscent, at: hhea + 4)
        put(-newDescent, at: hhea + 6)
        put(0, at: hhea + 8)
        if let os2 = tables["OS/2"], os2 + 74 <= bytes.count {
            put(newAscent, at: os2 + 68)
            put(-newDescent, at: os2 + 70)
            put(0, at: os2 + 72)
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData), let font = CGFont(provider) else { return nil }
        return Tight(font: font, ascentEm: Double(newAscent) / unitsPerEm, descentEm: Double(newDescent) / unitsPerEm)
    }
}
