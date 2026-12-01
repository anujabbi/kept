import CoreText
import SwiftUI
import Testing
@testable import KeptUI

/// The type scale's layout, checked against what Android does with the same style: the first
/// baseline sits the font's ascent (0.93 em) below the top, baselines are one line height apart,
/// and the box ends the descent (0.27 em) below the last baseline.
@MainActor
struct TextStyleTests {
    private static let margin = 40.0
    private static let ascentEm = 0.93
    private static let naturalEm = 1.2

    /// Lays out `lines` lines of "H" and returns the text's height and the baseline of each line.
    private func layout(_ style: KeptTextStyle, lines: Int, engine: LineHeightEngine, fontScale: Double = 1) throws -> (height: Double, baselines: [Double]) {
        let text = Array(repeating: "H", count: lines).joined(separator: "\n")
        let view = Text(text).foregroundStyle(.black).keptTextStyle(style, engine: engine)
            .padding(.vertical, Self.margin).environment(\.keptFontScale, fontScale)
        let scale = 4.0
        let image = try Render.png(view, width: 300, scale: scale, name: "textstyle-probe").image
        let pixels = Pixels(image, scale: scale)
        // The bottom of an "H" is its baseline.
        return (Double(image.height) / scale - 2 * Self.margin, pixels.inkRuns.map { $0.bottom - Self.margin })
    }

    private static let tight: [(String, KeptTextStyle)] = [
        ("display", DaybreakType.display), ("headline", DaybreakType.headline), ("pageTitle", DaybreakType.pageTitle),
        ("timer", DaybreakType.timer), ("bigTime", BigTimeStyle),
    ]
    private static let loose: [(String, KeptTextStyle)] = [
        ("section", DaybreakType.section), ("rowTitle", DaybreakType.rowTitle), ("body", DaybreakType.body),
        ("bodySmall", DaybreakType.bodySmall), ("caption", DaybreakType.caption), ("smallLabel", DaybreakType.smallLabel),
        ("button", DaybreakType.button), ("tab", DaybreakType.tab), ("headlineMedium", KeptTypography.headlineMedium),
        ("labelSmall", KeptTypography.labelSmall),
    ]

    private func expectAndroidBox(_ name: String, _ style: KeptTextStyle, engine: LineHeightEngine, fontScale: Double = 1) throws {
        let size = style.scaledFontSize(fontScale: fontScale)
        let lineHeight = style.scaledLineHeight(fontScale: fontScale)
        for lines in 1...3 {
            let got = try layout(style, lines: lines, engine: engine, fontScale: fontScale)
            let height = Double(lines - 1) * lineHeight + Self.naturalEm * size
            #expect(abs(got.height - height) <= 0.5, "\(name) \(engine) × \(lines): height \(got.height), Android \(height)")
            #expect(got.baselines.count == lines, "\(name) \(engine) × \(lines): \(got.baselines)")
            for (line, baseline) in got.baselines.enumerated() {
                let want = Self.ascentEm * size + Double(line) * lineHeight
                #expect(abs(baseline - want) <= 0.5, "\(name) \(engine) × \(lines): line \(line) baseline \(baseline), Android \(want)")
            }
        }
    }

    @Test func tightStylesMatchAndroidWithTheLineHeightModifier() throws {
        for (name, style) in Self.tight { try expectAndroidBox(name, style, engine: .lineHeightModifier) }
    }

    /// What iOS 17 to 25 run: the same boxes from the font with tightened metrics.
    @Test func tightStylesMatchAndroidWithTightFontMetrics() throws {
        for (name, style) in Self.tight { try expectAndroidBox(name, style, engine: .tightMetrics) }
    }

    @Test func looseStylesMatchAndroid() throws {
        for (name, style) in Self.loose {
            try expectAndroidBox(name, style, engine: .lineHeightModifier)
            try expectAndroidBox(name, style, engine: .tightMetrics)
        }
    }

    @Test func fontScaleScalesSizeAndLineHeight() throws {
        try expectAndroidBox("headline ×2", DaybreakType.headline, engine: .lineHeightModifier, fontScale: 2)
        try expectAndroidBox("headline ×2", DaybreakType.headline, engine: .tightMetrics, fontScale: 2)
        try expectAndroidBox("body ×2", DaybreakType.body, engine: .current, fontScale: 2)
    }

    /// A fitted headline is the same style at a smaller size, so its line height shrinks with it.
    @Test func aScaledDownHeadlineKeepsItsProportions() throws {
        let small = DaybreakType.headline.copy(fontSize: 40 * 0.6, lineHeight: 40 * 0.6)
        try expectAndroidBox("headline × 0.6", small, engine: .lineHeightModifier)
        try expectAndroidBox("headline × 0.6", small, engine: .tightMetrics)
    }

    @Test func tightMetricsKeepPlainLettersInsideTheLine() throws {
        for (name, style) in Self.tight {
            let em = style.lineHeight / style.fontSize
            let tight = try #require(KeptFontMetrics.tight(style.cut, lineHeightEm: em), "\(name)")
            #expect(abs(tight.ascentEm + tight.descentEm - em) < 0.0011, "\(name)")
            #expect(tight.ascentEm >= 0.743 && tight.descentEm >= 0.194, "\(name): \(tight.ascentEm) + \(tight.descentEm)")
            let font = CTFontCreateWithGraphicsFont(tight.font, 100, nil, nil)
            #expect(abs(CTFontGetAscent(font) - tight.ascentEm * 100) < 0.01)
            #expect(abs(CTFontGetDescent(font) - tight.descentEm * 100) < 0.01)
            #expect(CTFontGetLeading(font) == 0)
        }
    }

    /// Android 14's font scaling: small text grows by the whole scale, large text by less.
    @Test func sizesGrowWithTheFontScaleAsOnAndroid() {
        func points(_ sp: Double, _ scale: Double) -> Double { FontScaling.points(sp: sp, fontScale: scale) }
        #expect(points(16, 1) == 16)
        #expect(points(12, 2) == 24 && points(14, 2) == 26 && points(18, 2) == 30 && points(30, 2) == 38)
        // Between two rows of the table: 16sp is halfway from 14 to 18.
        #expect(abs(points(16, 2) - 28) < 1e-9)
        #expect(abs(points(13, 2) - 25) < 1e-9)
        #expect(abs(points(40, 2) - (38 + 10.0 / 70 * 62)) < 1e-9)
        // Under the table's first row sizes scale from zero; past its last they do not scale.
        #expect(abs(points(4, 2) - 8) < 1e-9 && abs(points(-0.5, 2) - -1) < 1e-9)
        #expect(points(120, 2) == 120)
        #expect(points(14, 1.5) == 22 && points(14, 1.3) == 18.8 && points(14, 1.15) == 16.4)
        // A scale between two tables blends them; one outside them is linear.
        #expect(abs(points(14, 1.9) - 25.2) < 1e-9)
        #expect(abs(points(14, 1.02) - 14.28) < 1e-9)
        #expect(points(14, 2.5) == 35)
        #expect(points(14, 0.85) == 14 * 0.85)
        // The line height keeps its proportion to the size.
        #expect(abs(DaybreakType.rowTitle.scaledFontSize(fontScale: 2) - 28) < 1e-9)
        #expect(abs(DaybreakType.rowTitle.scaledLineHeight(fontScale: 2) - 21.0 / 16 * 28) < 1e-9)
        #expect(DaybreakType.rowTitle.scaledLineHeight() == 21)
    }

    @Test func timerFiguresAreTabular() {
        let timer = DaybreakType.timer
        #expect(abs(timer.width(text: "1111") - timer.width(text: "0000")) < 0.001)
        #expect(abs(BigTimeStyle.width(text: "11:11") - BigTimeStyle.width(text: "00:00")) < 0.001)
        // The same cut without "tnum" has proportional figures, so the feature is what does it.
        var plain = timer
        plain.fontFeatureSettings = nil
        #expect(plain.width(text: "1111") < plain.width(text: "0000") - 1)
    }

    @Test func trackingIsAShareOfTheSizeOrFixed() {
        #expect(abs(DaybreakType.display.tracking() - -1.56) < 1e-9)
        #expect(abs(DaybreakType.headline.copy(fontSize: 20).tracking() - -0.4) < 1e-9)
        #expect(KeptTypography.headlineMedium.tracking() == -0.5)
        #expect(KeptTypography.headlineMedium.tracking(fontScale: 2) == -1)
        #expect(abs(DaybreakType.headline.tracking(fontScale: 2) - -0.02 * DaybreakType.headline.scaledFontSize(fontScale: 2)) < 1e-9)
        #expect(DaybreakType.body.tracking() == 0)
    }

    @Test func aFamilyPicksItsNearestCut() {
        #expect(Bricolage.cut(.medium) == .medium)
        #expect(Bricolage.cut(.semiBold) == .semibold)
        #expect(Bricolage.cut(.bold) == .bold)
        #expect(Bricolage.cut(.extraBold) == .extrabold)
        // Regular is not bundled: Medium stands in, as on Android.
        #expect(Bricolage.cut(.normal) == .medium)
        #expect(Bricolage.cut(.light) == .medium)
        #expect(Bricolage.cut(.black) == .extrabold)
        #expect(BricolageDisplay.cut(.bold) == .displayExtrabold)
        #expect(BricolageDisplay.cut(.medium) == .displayExtrabold)
    }

    @Test func theTypeScaleIsTheAndroidOne() {
        let d = DaybreakType.self
        func row(_ s: KeptTextStyle) -> [Double] { [s.fontSize, s.lineHeight, Double(s.fontWeight.rawValue)] }
        #expect(row(d.display) == [52, 49.92, 800] && d.display.cut == .displayExtrabold && d.display.letterSpacing == .em(-0.03))
        #expect(row(d.headline) == [40, 40, 800] && d.headline.cut == .displayExtrabold && d.headline.letterSpacing == .em(-0.02))
        #expect(row(d.pageTitle) == [34, 34.68, 800] && d.pageTitle.cut == .displayExtrabold && d.pageTitle.letterSpacing == .em(-0.02))
        #expect(row(d.section) == [18, 24, 700] && d.section.cut == .bold)
        #expect(row(d.rowTitle) == [16, 21, 700] && d.rowTitle.cut == .bold)
        #expect(row(d.body) == [15, 21, 500] && d.body.cut == .medium)
        #expect(abs(d.bodySmall.lineHeight - 19.6) < 1e-9 && d.bodySmall.fontSize == 14 && d.bodySmall.cut == .medium)
        #expect(row(d.caption) == [13, 18, 500])
        #expect(row(d.smallLabel) == [12, 16, 700])
        #expect(row(d.button) == [17, 22, 700])
        #expect(row(d.tab) == [13, 16, 700])
        #expect(row(d.timer) == [84, 84, 800] && d.timer.cut == .displayExtrabold && d.timer.fontFeatureSettings == "tnum")
        #expect(row(BigTimeStyle) == [44, 48, 800] && BigTimeStyle.cut == .displayExtrabold && BigTimeStyle.fontFeatureSettings == "tnum")
    }
}
