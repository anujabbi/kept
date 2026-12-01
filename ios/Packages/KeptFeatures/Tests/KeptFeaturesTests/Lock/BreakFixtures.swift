import KeptCore
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// Where the break page puts its parts on a screen of `size`, worked out as the view works it out
/// (`BreakFrame`), for the checks the Android tests make on the laid-out screen.
@MainActor
struct BreakGeometry {
    let frame: BreakFrame
    let size: CGSize
    let fontScale: Double

    init(size: CGSize, fontScale: Double) {
        frame = BreakFrame.of(size: size, insets: WindowInsets(), fontScale: fontScale, displayScale: Shot.scale)
        self.size = size
        self.fontScale = fontScale
    }

    var crest: Double { Double(frame.spot.crestDp) }

    var headline: Box {
        let column = Double(BreakSprig.textWidthDp)
        let measured = frame.headlineStyle.measure(text: BreakCopy.headline, width: column, fontScale: fontScale)
        return Box(left: 24, top: 60, right: 24 + measured.width, bottom: 60 + measured.height)
    }

    var bubble: Box {
        let left = Double(BreakSprig.bubbleLeftDp), top = Double(frame.spot.bubbleTopDp)
        return Box(left: left, top: top, right: left + frame.pleaWidth + 2 * BreakFrame.bubblePadX, bottom: top + Double(frame.bubbleHeightDp))
    }

    var sprig: Box {
        let left = Double(frame.spot.sprigLeftDp), top = Double(frame.spot.sprigTopDp), side = Double(frame.spot.sprigDp)
        return Box(left: left, top: top, right: left + side, bottom: top + side)
    }

    /// Sprig's drawn body inside its box, in 120ths of the box, as three nested rectangles under
    /// the rounded top (`M16 160 V84 C16 52 34 34 60 34 …`): text may sit inside the box's empty
    /// corners but never on the body itself.
    var body: [Box] {
        let k = sprig.width / 120
        return [(16.0, 60.0, 104.0, 120.0), (28, 47, 92, 120), (40, 37, 80, 120)].map {
            Box(left: sprig.left + $0.0 * k, top: sprig.top + $0.1 * k, right: sprig.left + $0.2 * k, bottom: sprig.top + $0.3 * k)
        }
    }
}

/// The break page's fixed parts measured on their own at `width`.
@MainActor
struct BreakHeights {
    let costs: Double
    let clock: Double
    let footer: Double

    init(_ state: LockUi, secondsLeft: Int, size: CGSize, fontScale: Double) throws {
        let face = BreakFace.of(state: state, secondsLeft: secondsLeft)
        let compact = BreakSprig.compact(LockPixelGrid.whole(size.height))
        costs = try naturalHeight("break_costs", width: size.width, fontScale: fontScale) { BreakCostsList(costs: face.costs, compact: compact) }
        clock = try naturalHeight("break_clock", width: size.width, fontScale: fontScale) { BreakCountdownClock(face: face, width: size.width - 48, compact: compact) }
        footer = try naturalHeight("break_footer", width: size.width, fontScale: fontScale) {
            BreakFooter(face: face, width: size.width, onCancel: {}, onConfirm: {}, compact: compact)
        }
    }
}

/// `assertBreakFits`: at font 1.0, 1.3 and 2.0, normal and last resort, at 60 and 0 seconds: the
/// headline and the plea never break inside a word; neither touches Sprig's body; the bubble
/// clears the headline; Sprig rises over the hill (top above the crest) and its box bottom is
/// behind the hill at both lower corners; the clock is one line and never cut; both buttons are
/// whole and on screen.
@MainActor
func expectBreakFits(width: Double, height: Double) throws {
    let size = CGSize(width: width, height: height)
    for f in [1.0, 1.3, 2.0] {
        let g = BreakGeometry(size: size, fontScale: f)
        for state in [BreakFixtures.normal, BreakFixtures.lastResort] {
            for secs in [60, 0] {
                let at = "\(state.overCap ? "last resort" : "normal") \(secs)s at \(f) on \(Int(width)) × \(Int(height))"
                #expect(noWordSplit(BreakCopy.headline, g.frame.headlineStyle, width: Double(BreakSprig.textWidthDp), fontScale: f), "\(at): the headline splits a word")
                #expect(noWordSplit(BreakCopy.plea, g.frame.pleaStyle, width: g.frame.pleaWidth, fontScale: f), "\(at): the plea splits a word")
                for b in g.body {
                    #expect(!g.headline.overlaps(b), "\(at): headline \(g.headline) is on Sprig's body \(b)")
                    #expect(!g.bubble.overlaps(b), "\(at): bubble \(g.bubble) is on Sprig's body \(b)")
                }
                #expect(!g.bubble.overlaps(g.headline), "\(at): bubble \(g.bubble) overlaps the headline \(g.headline)")
                #expect(g.bubble.left >= 0 && g.bubble.right <= width, "\(at): bubble runs off the screen")
                #expect(g.bubble.bottom <= g.crest, "\(at): bubble ends below the crest")
                for x in [g.sprig.left, min(g.sprig.right, width)] {
                    #expect(g.sprig.bottom >= hillAt(x, crest: g.crest, width: width) + 1, "\(at): Sprig's bottom \(g.sprig.bottom) is not below the hill at x=\(x)")
                }
                #expect(g.sprig.top < g.crest, "\(at): Sprig's top \(g.sprig.top) is under the crest \(g.crest)")

                // The clock is fitted to "0:00", so it is one line and never wider than its room.
                let timer = g.frame.compact ? DaybreakType.timer.copy(fontSize: 60, lineHeight: 60) : DaybreakType.timer
                let fitted = fitLongestWord(text: "0:00", style: timer, width: width - 48, fontScale: f)
                #expect(fitted.width(text: BreakCountdown.clock(secs), fontScale: f) <= width - 48 + 0.5, "\(at): the clock is wider than the screen")

                let heights = try BreakHeights(state, secondsLeft: secs, size: size, fontScale: f)
                // "Never mind, go back" (60 at least) over "Unlock" (52 at least), 6 apart, over the bottom margin.
                let margin = g.frame.compact ? 16.0 : 28.0
                #expect(heights.footer >= 60 + 6 + 52 + margin - 0.5, "\(at): the buttons are cut (\(heights.footer))")
                #expect(g.frame.skyHeight + heights.footer <= height + 0.5, "\(at): the buttons are pushed off the screen")
            }
        }
    }
}

/// How far the body scrolls at font 1.0: what "What it costs" and the clock take, less the room
/// between the hill and the buttons.
@MainActor
func breakScrollRange(width: Double, height: Double) throws -> (range: Double, costs: Double, viewport: Double) {
    let size = CGSize(width: width, height: height)
    let g = BreakGeometry(size: size, fontScale: 1)
    let heights = try BreakHeights(BreakFixtures.normal, secondsLeft: 60, size: size, fontScale: 1)
    // On a short screen the page starts 24 up into the hill.
    let viewport = height - g.frame.skyHeight - heights.footer + (g.frame.compact ? 24 : 0)
    return (max(0, heights.costs + heights.clock - viewport), heights.costs, viewport)
}
