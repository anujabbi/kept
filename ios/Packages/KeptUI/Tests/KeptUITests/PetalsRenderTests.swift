import KeptCore
import SwiftUI
import Testing
@testable import KeptUI

/// Renders the falling petals to PNGs (in `$KEPT_RENDER_DIR`) and holds one frame to the Android
/// golden of the "Promise kept" moment frozen a second in.
@MainActor
struct PetalsRenderTests {
    /// `RecapMotion.SHOWER` and `MomentMotion.SHOWER` of the Android app.
    static let recap = PetalShower.of(
        count: 14, x0: 12, xStep: 53, xMod: 360, delayStep: 37, delayMod: 11, durationMs: 2600, fallDp: 380, turnDeg: 320, fadeOutFrom: 0.8
    )
    static let moments = PetalShower.of(
        count: 18, x0: 8, xStep: 47, xMod: 370, delayStep: 29, delayMod: 13, durationMs: 2800, fallDp: 860, turnDeg: 360, fadeOutFrom: 0.85
    )

    @Test func easingMatchesTheCurve() {
        #expect(PetalEasing.transform(0) == 0)
        #expect(PetalEasing.transform(1) == 1)
        // cubic-bezier(.2, .6, .4, 1) at u = 0.5: x = 0.35, y = 0.725.
        #expect(abs(PetalEasing.transform(0.35) - 0.725) < 1e-9)
        var last = 0.0
        for step in 1...100 {
            let eased = PetalEasing.transform(Double(step) / 100)
            #expect(eased > last, "rises all the way")
            last = eased
        }
    }

    @Test func petalIsTenBySixteenWithOneSharpCorner() {
        let bounds = Petals.shape.boundingRect
        #expect(abs(bounds.minX) < 1e-9 && abs(bounds.minY) < 1e-9)
        #expect(abs(bounds.width - 10) < 1e-9 && abs(bounds.height - 16) < 1e-9)
        // The round corners reach 5 in; the sharp bottom-left one only 1.25. (`Path.contains` flattens
        // curves too coarsely for a corner this small, so the test asks Core Graphics.)
        let shape = Petals.shape.cgPath
        #expect(!shape.contains(CGPoint(x: 0.6, y: 0.6)))
        #expect(!shape.contains(CGPoint(x: 9.4, y: 0.6)))
        #expect(!shape.contains(CGPoint(x: 9.4, y: 15.4)))
        #expect(shape.contains(CGPoint(x: 0.6, y: 15.4)))
        #expect(!shape.contains(CGPoint(x: 0.2, y: 15.8)))
    }

    /// Both showers at a few moments, on the skies they fall over.
    @Test func showersThroughTime() throws {
        let times = [200, 700, 1_200, 1_800, 2_600, 3_400]
        func strip(_ shower: PetalShower, height: Double, ground: Color) -> some View {
            HStack(spacing: 6) {
                ForEach(times, id: \.self) { ms in
                    VStack(spacing: 2) {
                        Text("\(ms)ms").font(.system(size: 10, weight: .semibold)).foregroundStyle(DaybreakColors.faint)
                        Petals(shower: shower, elapsed: { ms }).frame(width: 390, height: height).background(ground)
                    }
                }
            }
        }
        let sheet = VStack(alignment: .leading, spacing: 10) {
            strip(Self.recap, height: 420, ground: Sky.gold)
            strip(Self.moments, height: 844, ground: Sky.night)
        }
        .padding(8)
        .background(DaybreakColors.cream)
        let rendered = try Render.png(sheet, width: 6 * 396 + 16, scale: 0.5, name: "petals-through-time")
        #expect(rendered.image.height > 0)
    }

    /// The petal's shape, large, upright and part-way through its turn.
    @Test func onePetalUpClose() throws {
        let sheet = HStack(spacing: 4) {
            ForEach([0.0, 80, 160, 240, 320], id: \.self) { degrees in
                Canvas { context, size in
                    var context = context
                    context.translateBy(x: size.width / 2, y: size.height / 2)
                    context.scaleBy(x: 8, y: 8)
                    context.rotate(by: .degrees(degrees))
                    context.translateBy(x: -PetalShower.wDp / 2, y: -PetalShower.hDp / 2)
                    context.fill(Petals.shape, with: .color(Color(argb: PetalShower.colours[0])))
                }
                .frame(width: 160, height: 160)
                .background(Sky.night)
            }
        }
        let rendered = try Render.png(sheet, width: 5 * 164, scale: 2, name: "petal-close-up")
        #expect(rendered.image.height > 0)
    }

    /// The "Promise kept" moment's golden is frozen 1000ms in, on a 412 × 915dp screen. Wherever a
    /// petal falls on plain sky there, the same petal is here: place, turn, colour and fade.
    @Test func petalsMatchTheAndroidGoldenAtOneSecond() throws {
        let golden = try #require(Goldens.golden("celebrate_moving_font1.0"), "missing golden celebrate_moving_font1.0")
        let theirs = try #require(GoldenPixels(golden))
        let mine = try #require(ImageRenderer.image(
            Petals(shower: Self.moments, elapsed: { 1_000 }).frame(width: 412, height: 915).background(Sky.gold), scale: Goldens.density
        ))
        let ours = try #require(GoldenPixels(mine))
        let sky = (r: 0xFF, g: 0xC2, b: 0x3D)
        func isSky(_ pixels: GoldenPixels, _ x: Int, _ y: Int) -> Bool {
            let i = (y * pixels.width + x) * 4
            return abs(Int(pixels.bytes[i]) - sky.r) <= 2 && abs(Int(pixels.bytes[i + 1]) - sky.g) <= 2 && abs(Int(pixels.bytes[i + 2]) - sky.b) <= 2
        }

        var compared = 0
        for (index, petal) in Self.moments.petals.enumerated() {
            guard let t = Self.moments.progress(p: petal, ms: 1_000) else { continue }
            let e = PetalEasing.transform(t)
            // A box around the petal, wide enough for any turn, in the golden's pixels.
            let cx = (petal.xDp + 5) * Goldens.density
            let cy = (PetalShower.topDp + Self.moments.fallDp * e + 8) * Goldens.density
            let reach = 12 * Goldens.density
            let left = max(0, Int(cx - reach)), right = min(theirs.width, ours.width, Int(cx + reach))
            let top = max(0, Int(cy - reach)), bottom = min(theirs.height, ours.height, Int(cy + reach))
            guard left < right, top < bottom else { continue }
            let xs = left..<right
            let ys = top..<bottom
            // Only petals on open sky: the box's edge is all sky in the golden (no Sprig, ring or words).
            let onOpenSky = xs.allSatisfy { isSky(theirs, $0, ys.lowerBound) && isSky(theirs, $0, ys.upperBound - 1) }
                && ys.allSatisfy { isSky(theirs, xs.lowerBound, $0) && isSky(theirs, xs.upperBound - 1, $0) }
            guard onOpenSky else { continue }
            var apart = 0
            var painted = 0
            for y in ys {
                for x in xs {
                    let i = (y * theirs.width + x) * 4
                    let j = (y * ours.width + x) * 4
                    let d = max(
                        abs(Int(theirs.bytes[i]) - Int(ours.bytes[j])), abs(Int(theirs.bytes[i + 1]) - Int(ours.bytes[j + 1])),
                        abs(Int(theirs.bytes[i + 2]) - Int(ours.bytes[j + 2]))
                    )
                    if d > 40 { apart += 1 }
                    if !isSky(ours, x, y) { painted += 1 }
                }
            }
            compared += 1
            #expect(painted > 200, "petal \(index) is drawn")
            #expect(Double(apart) < Double(painted) * 0.08, "petal \(index): \(apart) of its \(painted) pixels differ from the Android golden")
        }
        #expect(compared >= 6, "petals on open sky to compare")

        let sheet = HStack(spacing: 8) {
            Image(decorative: golden, scale: Goldens.density)
            Image(decorative: mine, scale: Goldens.density)
        }
        try Render.png(sheet, width: 2 * 412 + 8, scale: 1, name: "petals-vs-android")
    }
}
