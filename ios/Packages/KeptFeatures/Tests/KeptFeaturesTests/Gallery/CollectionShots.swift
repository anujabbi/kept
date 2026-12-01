// Port of feature/gallery/CollectionShots.kt.

import CoreGraphics
import Foundation
import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

enum CollectionFixtures {
    private static let start = LocalDate.of(2026, 8, 1)

    /// Gallery rows for every form passed on the way to a `streak`-day streak.
    static func cards(_ streak: Int) -> [GalleryCard] {
        SprigForm.allCases
            .filter { $0.streakThreshold >= 1 && $0.streakThreshold <= streak }
            .enumerated()
            .map { i, f in GalleryCard(id: i + 1, form: f, unlockedDate: start.plusDays(f.streakThreshold), streakAtUnlock: f.streakThreshold, seen: true) }
    }

    static func day(_ streak: Int, cards: [GalleryCard]? = nil) -> GalleryUi {
        GalleryUi(cards: cards ?? self.cards(streak), state: SprigState(streakDays: streak, bestStreak: streak))
    }

    /// The issue's three states: day 0, day 12 (Bloom, as in the design) and day 100.
    static let day0 = day(0)
    static let day12 = day(12)
    static let day100 = day(100)

    static let all: [(String, GalleryUi)] = [("day0", day0), ("day12", day12), ("day100", day100)]
}

/// The Sprig tab as the app shows it: the page, then the fixed tab bar.
struct CollectionFrame: View {
    let s: GalleryUi
    var onOpenForm: (SprigForm) -> Void = { _ in }
    /// How far the page is scrolled, in points; it is drawn `pageHeight` tall and moved up.
    var scrolled = 0.0
    var pageHeight: Double?

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .overlay(alignment: .top) {
                    GalleryContent(s: s, onOpenForm: onOpenForm).frame(height: pageHeight.map { CGFloat($0) }).offset(y: -scrolled)
                }
                .clipped()
            KeptTabBar(selected: .sprig, onSelect: { _ in })
        }
    }
}

/// Screenshots and fit checks of the Sprig tab for one screen size (`prefix` names it in the
/// golden), shared by the 412 × 915 and 360 × 640 test structs.
@MainActor
struct CollectionShots {
    let prefix: String
    /// The screen the goldens with this prefix were taken on.
    let screen: (width: Double, height: Double)

    init(_ prefix: String) throws {
        self.prefix = prefix
        screen = try PageGolden.size("collection\(prefix)_day12_font1.0")
    }

    /// What is left is the edge of every letter and shape (the two renderers smooth edges
    /// differently) and, at font 2.0, text a little wider than Android's.
    private func tolerance(_ fontScale: Double) -> Double { fontScale > 1 ? 0.035 : 0.02 }

    func shot(_ name: String, _ s: GalleryUi, _ fontScale: Double) throws {
        let golden = "collection\(prefix)_\(name)_font\(fontScale)"
        let result = try PageGolden.compare(golden, fontScale: fontScale) { CollectionFrame(s: s) }
        #expect(result.share < tolerance(fontScale), "\(golden): \(result.share * 100)% of pixels apart")
    }

    /// The tab bar's height in these shots: 74pt under its 1.5pt line, nothing below it.
    static let tabBar = 75.5

    /// Where the last card ends on the page, in points from the page's top: the lowest row that
    /// is not the cream page, found on a drawing tall enough to hold all of it.
    func lastCardBottom(_ s: GalleryUi, _ fontScale: Double) throws -> Double {
        let tall = 2_400.0
        let pixels = try Shot.page("collection_whole", fontScale: fontScale, width: screen.width, height: tall) { GalleryContent(s: s, onOpenForm: { _ in }) }
        let cream: UInt32 = 0xFFFF_F9F1
        for y in stride(from: pixels.height - 1, through: 0, by: -1) {
            for x in 0..<pixels.width where pixels.argb(x: x, y: y) != cream { return Double(y + 1) / pixels.scale }
        }
        throw PageGolden.Failure.missing("a card on the page")
    }

    /// The page scrolled to its end: the last row of the grid sits above the tab bar. As on
    /// Android, scrolled just far enough to bring the last card into view.
    func scrolledShot(_ name: String, _ s: GalleryUi, _ fontScale: Double) throws {
        let golden = "collection\(prefix)_\(name)_end_font\(fontScale)"
        let bottom = try lastCardBottom(s, fontScale)
        let viewport = screen.height - Self.tabBar
        // Android scrolls by whole pixels.
        let scrolled = max(0, ((bottom - viewport) * Goldens.density).rounded() / Goldens.density)
        let result = try PageGolden.compare(golden, fontScale: fontScale) { CollectionFrame(s: s, scrolled: scrolled, pageHeight: 2_400) }
        // Both pages end with the last card on the tab bar. Android's page is 2 to 5 pixels longer
        // by then (it rounds every text and space to whole pixels), so the rows further up sit
        // that much apart, which doubles the share of pixels that differ.
        #expect(result.share < 0.065, "\(golden): \(result.share * 100)% of pixels apart")
    }

    /// How the page laid itself out for `s`.
    func layout(_ s: GalleryUi, _ fontScale: Double) throws -> CollectionMetrics {
        let recorder = CollectionMetricsRecorder()
        try Shot.page("collection_fits", fontScale: fontScale, width: screen.width, height: screen.height) {
            CollectionFrame(s: s).environment(\.collectionMetrics, recorder)
        }
        guard let metrics = recorder.last else { throw PageGolden.Failure.missing("the layout of the Sprig tab") }
        return metrics
    }

    /// Every state at font 1.0, 1.3 and 2.0: the headline never splits inside a word, the pill
    /// never wraps or overflows, Sprig's box touches none of the hero text, and Sprig's bottom is
    /// under the hill (the crest is at least 1pt above it, and its lower corners are below the
    /// ellipse).
    func everyStateFits() throws {
        for f in [1.0, 1.3, 2.0] {
            for (name, s) in CollectionFixtures.all {
                let at = "\(name)\(prefix) at font \(f)"
                let m = try layout(s, f)
                let words = GalleryContent(s: s, onOpenForm: { _ in }).words
                assertNoWordSplit(words.headline, style: m.headlineStyle, width: m.textWidth, fontScale: f, at)
                // The pill is one line (it does not wrap at all) and its words fit the room inside its padding.
                let pill = m.pillStyle.width(text: words.pill, fontScale: f)
                #expect(!words.pill.contains("\n"), "\(at): the pill wraps")
                #expect(pill <= m.textWidth - 24 + 0.5, "\(at): the pill is cut off (\(pill) > \(m.textWidth - 24))")
                // The hero's three texts stay inside their column, which ends before Sprig's box begins.
                let textRight = m.textLeft + m.textWidth
                let overlaps = textRight > m.sprigLeft && m.textBottom > m.sprigTop && m.textTop < m.sprigBottom
                #expect(!overlaps, "\(at): Sprig (from x \(m.sprigLeft)) overlaps the hero text (to x \(textRight))")
                let width = m.width
                let a = width / 2 + 60
                func hillAt(_ x: Double) -> Double {
                    let k = min(max((x - width / 2) / a, -1), 1)
                    return m.crest + 48 - 48 * (1 - k * k).squareRoot()
                }
                for x in [m.sprigLeft, m.sprigRight] {
                    #expect(m.sprigBottom >= hillAt(x) + 1, "\(at): Sprig's bottom \(m.sprigBottom) is not behind the hill (\(hillAt(x))) at x=\(x)")
                }
                #expect(m.sprigTop < m.crest, "\(at): Sprig's top \(m.sprigTop) is under the crest \(m.crest)")
                // Hero text ends above the crest, so the hill never covers it.
                #expect(m.textBottom <= m.crest, "\(at): the pill runs into the hill")
            }
        }
    }
}
