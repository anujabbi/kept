// Port of feature/celebration/MomentsBehaviourTest.kt.

import CoreGraphics
import KeptCore
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// What "Sprig evolves" does when touched and animated (issue #130). The five checks of the
/// "Promise kept" moment in the Android file are of a KeptUI view, and are made where it lives
/// (KeptUI's `MomentsLiveTests` and `MomentsRenderTests`).
@MainActor
@Suite(.serialized)
struct MomentsBehaviourTests {
    @Test func evolveShowsTheCopyAndItsButtons() async throws {
        #expect(EvolveCopy.kept(14) == "14 days kept")
        #expect(EvolveCopy.headline(.thicket) == "Sprig is now Thicket")
        #expect(EvolveCopy.line(.thicket) == "New outfit: a scarf and a cardigan. Next up is Grove, at day 30.")
        #expect(EvolveCopy.share == "Share")
        #expect(EvolveCopy.carryOn == "Carry on")
        let tags = Tags.layout { SprigEvolvesContent(form: .thicket, daysKept: 14, onShare: {}, onCarryOn: {}) }
        for tag in ["evolve", "evolve_kept", "evolve_headline", "evolve_line", "evolve_share", "evolve_carry_on"] {
            #expect(tags.has(tag), "\(tag)")
        }
        // The two buttons share the row, 56pt tall, "Share" on the left.
        let share = try tags.frame("evolve_share")
        let carryOn = try tags.frame("evolve_carry_on")
        #expect(share.maxX < carryOn.minX && abs(share.width - carryOn.width) < 1)
        #expect(share.height >= 56 && carryOn.height >= 56)

        try await LiveStage.whenClicksLand {
            var shared = 0
            var carriedOn = 0
            let stage = LiveStage { SprigEvolvesContent(form: .thicket, daysKept: 14, onShare: { shared += 1 }, onCarryOn: { carriedOn += 1 }) }
            defer { stage.close() }
            await stage.settle()
            try await stage.click("evolve_share")
            try await stage.click("evolve_carry_on")
            #expect(shared == 1)
            #expect(carriedOn == 1)
        }
    }

    @Test func theFinalFormHasNoNextUp() {
        #expect(EvolveCopy.line(.celestial) == "New outfit: a starry cape and a halo.")
    }

    /// How many pixels of the strip left of the words (8 to 20pt in, where the first petal falls
    /// and nothing else is drawn) are not night sky.
    private func petalPixels(_ name: String, reduceMotion: Bool) throws -> Int {
        let render = try EvolveRender.draw(name, form: .bud, daysKept: 3, frozenAtMs: reduceMotion ? nil : 500, reduceMotion: reduceMotion)
        let pixels = try #require(GoldenPixels(render.image))
        let night = (r: 0x2B, g: 0x27, b: 0x60)
        var count = 0
        for y in 0..<pixels.height {
            for x in Int(8 * Goldens.density)..<Int(20 * Goldens.density) where pixels.distance(x, y, from: night) > 40 { count += 1 }
        }
        return count
    }

    @Test func evolvePlaysPetalsWithMotionAndNoneWithReduceMotion() throws {
        // Half a second in, the first petal is a third of the way down the left edge.
        #expect(try petalPixels("evolve_petals_moving", reduceMotion: false) > 200)
    }

    @Test func evolveWithReduceMotionHasNoPetals() throws {
        #expect(try petalPixels("evolve_petals_still", reduceMotion: true) == 0)
    }

    /// `MomentShots.headlinesKeepWordsWhole`, for the evolution: no headline splits inside a word,
    /// at font 1.0, 1.3 and 2.0, for every form, on the 412pt and the 360pt screen.
    @Test func headlinesKeepWordsWhole() throws {
        for screen in [Screen.phone, .narrow] {
            let column = Double(Int(screen.widthPoints) - 56)
            for f in [1.0, 1.3, 2.0] {
                for form in evolvedForms {
                    let headline = EvolveCopy.headline(form)
                    let style = evolveHeadlineStyle(headline, width: column, fontScale: f)
                    for word in headline.split(separator: " ") {
                        let width = style.width(text: String(word), fontScale: f)
                        #expect(width <= column, "evolve \(form) at font \(f): \"\(word)\" is \(width)pt in \(column)pt")
                    }
                    let tags = Tags.layout(fontScale: f, screen: screen) { SprigEvolvesContent(form: form, daysKept: reachedAt(form), onShare: {}, onCarryOn: {}) }
                    #expect(try tags.frame("evolve_headline").width <= column + 0.5, "evolve \(form) at font \(f)")
                }
            }
        }
    }
}
