// Port of the fit checks in feature/recap/RecapFixtures.kt (`assertRecapFits`, `recapScrollDp`).

import CoreText
import Foundation
import KeptCore
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// Every line of `text`, laid out in `style` at `width`, ends between words, never inside one
/// ("Instagra|m"), and nothing is cut off. `at` names the case in the failure message.
/// Port of `assertNoWordSplit` in `core/ui/shots/WordBreaks.kt`, on the paragraph `KeptText` draws.
func assertNoWordSplit(_ text: String, style: KeptTextStyle, width: Double, fontScale: Double, _ at: String, maxLines: Int? = nil, softWrap: Bool = true) {
    let paragraph = TextParagraph(
        spans: [AnnotatedString.Span(text)], style: style, fontScale: fontScale, textAlign: .start, textDecoration: nil,
        softWrap: softWrap, maxLines: maxLines, overflow: .clip
    )
    let string = text as NSString
    let ends = paragraph.frame(width: (width + 0.01).rounded(.down)).lines.map { line -> Int in
        let range = CTLineGetStringRange(line.line)
        return range.location + range.length
    }
    let lines = zip([0] + ends.dropLast(), ends).map { string.substring(with: NSRange(location: $0, length: $1 - $0)) }
    for end in ends.dropLast() {
        let between = end >= string.length || string.character(at: end - 1) == 0x20 || string.character(at: end) == 0x20
        #expect(between, "\(at): \"\(text)\" breaks inside a word: \(lines)")
    }
    #expect(ends.last == string.length, "\(at): \"\(text)\" is cut off: \(lines)")
}

/// How many lines `text` takes in `style` at `width`.
func lineCount(_ text: String, style: KeptTextStyle, width: Double, fontScale: Double) -> Int {
    TextParagraph(
        spans: [AnnotatedString.Span(text)], style: style, fontScale: fontScale, textAlign: .start, textDecoration: nil,
        softWrap: true, maxLines: nil, overflow: .clip
    ).frame(width: (width + 0.01).rounded(.down)).lines.count
}

@MainActor
enum RecapFits {
    /// A screen of `widthDp` × `heightDp` at the goldens' 420dpi: whole pixels, so a little under the dp asked for.
    static func screen(_ widthDp: Double, _ heightDp: Double) -> (width: Double, height: Double) {
        ((widthDp * Goldens.density).rounded(.down) / Goldens.density, (heightDp * Goldens.density).rounded(.down) / Goldens.density)
    }

    /// Draws the recap for `ui` as a screenshot test does and returns how it laid itself out, with the drawing.
    static func layout(
        _ ui: RecapUi, fontScale: Double, screen: (width: Double, height: Double), name: String = "recap_fits"
    ) throws -> (metrics: RecapMetrics, pixels: Pixels) {
        let recorder = RecapMetricsRecorder()
        let pixels = try Shot.page(name, fontScale: fontScale, width: screen.width, height: screen.height) {
            RecapContent(s: ui, onClose: {}).environment(\.recapMetrics, recorder)
        }
        guard let metrics = recorder.last else { throw PageGolden.Failure.missing("the layout of \(name)") }
        return (metrics, pixels)
    }

    /// How far the page scrolls, in points.
    static func recapScrollDp(_ ui: RecapUi, fontScale: Double, screen: (width: Double, height: Double)) throws -> Double {
        try layout(ui, fontScale: fontScale, screen: screen).metrics.scrollRange
    }

    /// How wide the bar comes out on a screen `widthDp` wide: the card's inside, less the two
    /// forms (a 48pt Sprig over its name, as wide as the wider of the two) and the 10pt on each side of it.
    static func barWidth(_ progress: RecapProgress.Toward, widthDp: Double, fontScale: Double) -> Double {
        func mini(_ form: SprigForm) -> Double { max(48, DaybreakType.smallLabel.width(text: form.displayName, fontScale: fontScale).rounded(.up)) }
        return widthDp - 2 * 20 - 2 * 16 - mini(progress.from) - mini(progress.to) - 2 * 10
    }

    /// For every outcome and the final form, at font 1.0, 1.3 and 2.0: the headline and the line never
    /// break inside a word; Sprig's box clears the text, rises over the crest, and its bottom is behind
    /// the hill at both lower corners; the stats start on the cream, below the hill's edge, and their
    /// values are one line; the card ends above the buttons; both buttons are whole and 48pt or taller.
    static func assertRecapFits(_ screen: (width: Double, height: Double)) throws {
        let widthDp = screen.width
        for f in [1.0, 1.3, 2.0] {
            for (name, ui) in RecapFixtures.fits {
                let at = "\(name) at \(f)"
                let m = try layout(ui, fontScale: f, screen: screen).metrics
                let words = RecapContent(s: ui, onClose: {}).words
                assertNoWordSplit(words.headline, style: m.headlineStyle, width: m.textWidth, fontScale: f, at)
                let line = try #require(words.line)
                assertNoWordSplit(line.unbrokenAtHyphens, style: RecapContent.lineStyle, width: m.textWidth, fontScale: f, at)
                let lineBottom = m.textTop + m.textHeight
                #expect(m.sprigTop >= lineBottom, "\(at): Sprig's box (top \(m.sprigTop)) is on the line (bottom \(lineBottom))")
                #expect(m.sprigTop < m.crest, "\(at): Sprig's top \(m.sprigTop) is under the crest \(m.crest)")
                let a = widthDp / 2 + 60
                func hillAt(_ x: Double) -> Double {
                    let k = min(max((x - widthDp / 2) / a, -1), 1)
                    return m.crest + 48 - 48 * (1 - k * k).squareRoot()
                }
                for x in [m.sprigLeft, m.sprigRight] {
                    #expect(m.sprigBottom >= hillAt(x) + 1, "\(at): Sprig's bottom \(m.sprigBottom) is not behind the hill (\(hillAt(x))) at x=\(x)")
                }
                #expect(m.statsTop >= m.crest + 48, "\(at): the stats \(m.statsTop) start on the hill's slope (crest \(m.crest))")
                let done = try #require(words.done)
                let broken = try #require(words.broken)
                // The cell is laid out in whole points, as the page works it out from the screen's width.
                let statStyle = RecapContent.statStyle(done: done, broken: broken, cellWidth: Double((Int(widthDp) - 48) / 2), fontScale: f)
                for value in [done, broken] {
                    #expect(lineCount(value, style: statStyle, width: m.statWidth, fontScale: f) == 1, "\(at): \(value) wraps")
                    assertNoWordSplit(value, style: statStyle, width: m.statWidth, fontScale: f, at, maxLines: 1)
                }
                #expect(m.cardBottom <= m.buttonTop, "\(at): the card \(m.cardBottom) runs into the buttons \(m.buttonTop)")
                // Both buttons: 20pt from the sides, sharing the row.
                #expect(m.buttonHeight >= 47.9 && m.buttonWidth > 0 && 20 + 2 * m.buttonWidth + 12 <= widthDp - 20 + 0.5, "\(at): a button is too small or off the page")
                #expect(m.buttonTop + m.buttonHeight <= m.total + 0.5, "\(at): the buttons run off the page")
                // The stat labels start on one line: both values are drawn in the one `statStyle`.
                if (ui.record?.streakEnd ?? 0) < 100 {
                    guard case .toward(let toward) = RecapProgress.of(streak: ui.record?.streakEnd ?? 0, grows: ui.outcome == .kept) else {
                        Issue.record("\(at): no bar")
                        continue
                    }
                    let bar = barWidth(toward, widthDp: widthDp, fontScale: f)
                    #expect(bar >= 60, "\(at): the bar is squeezed to \(bar)pt")
                    // "Bud in 3 days" and "Day 0 of 3": 8pt apart on one line, or the second under the first.
                    let next = try #require(words.next)
                    let count = try #require(words.count)
                    let nextWidth = DaybreakType.rowTitle.copy(fontSize: 17, lineHeight: 22, fontWeight: .extraBold).width(text: next, fontScale: f)
                    let countWidth = DaybreakType.bodySmall.copy(fontWeight: .semiBold).width(text: count, fontScale: f)
                    let inner = widthDp - 2 * 20 - 2 * 16
                    let sideBySide = nextWidth + 12 + countWidth <= inner
                    #expect(!sideBySide || inner - countWidth - nextWidth >= 8, "\(at): \"\(next)\" touches \"\(count)\"")
                    #expect(min(countWidth, inner) <= inner + 0.5, "\(at): the day count runs off the card")
                }
            }
        }
    }
}
