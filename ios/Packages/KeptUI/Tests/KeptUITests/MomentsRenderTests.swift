import CoreGraphics
import Foundation
import ImageIO
import KeptCore
import SwiftUI
import Testing
@testable import KeptUI

/// The "Promise kept" moment rendered at the size of each Android golden (`celebrate_*` in
/// `app/src/test/screenshots`, taken by `MomentShots.kt`) and held to it pixel by pixel, and the
/// pixel checks of `MomentsPixelTest.kt`. The PNGs and the side-by-side sheets go to
/// `$KEPT_RENDER_DIR`.
@MainActor
struct MomentsRenderTests {
    /// A golden's name, and how `MomentShots.kt` took it.
    struct Case: Sendable, CustomTestStringConvertible {
        let golden: String
        let fontScale: Double
        /// Nil for the still goldens, which are taken with reduce motion on.
        var frozenAtMs: Int?
        /// The most pixels that may be clearly apart. What is left is the edges of the letters,
        /// which Android's renderer and Core Text do not draw alike, more of them at a large font.
        let limit: Double

        var testDescription: String { golden }
    }

    nonisolated static let cases = [
        Case(golden: "celebrate_font1.0", fontScale: 1, limit: 0.009),
        Case(golden: "celebrate_font2.0", fontScale: 2, limit: 0.015),
        Case(golden: "celebrate_360_font1.0", fontScale: 1, limit: 0.009),
        Case(golden: "celebrate_360_font2.0", fontScale: 2, limit: 0.015),
        Case(golden: "celebrate_moving_font1.0", fontScale: 1, frozenAtMs: 1_000, limit: 0.009),
    ]

    /// `PromiseKeptMoment(SprigForm.BLOOM, streakDays = 12, …)`, as every golden shows it.
    private func moment(frozenAtMs: Int? = nil, reduceMotion: Bool = true) -> some View {
        KeptTheme(reduceMotion: reduceMotion) {
            PromiseKeptMoment(form: .bloom, streakDays: 12, onCarryOn: {}, frozenAtMs: frozenAtMs)
        }
    }

    /// The moment as a picture of `width` × `height` pixels at the goldens' density. A 412 × 915dp
    /// Android screen is 1081 × 2401 pixels, a little under 412 × 915 points, and the layout counts
    /// in whole points, so a render is given the golden's pixels and not the nominal size.
    private func render(_ name: String, width: Int = 1081, height: Int = 2401, fontScale: Double = 1, frozenAtMs: Int? = nil, reduceMotion: Bool = true) throws -> CGImage {
        try Shot.page(name, fontScale: fontScale, width: Double(width) / Shot.scale, height: Double(height) / Shot.scale) {
            moment(frozenAtMs: frozenAtMs, reduceMotion: reduceMotion)
        }
        let image = try image(name)
        #expect(image.width == width && image.height == height, "\(name) is \(image.width) × \(image.height), not \(width) × \(height)")
        return image
    }

    /// A PNG `Shot.page` wrote.
    private func image(_ name: String) throws -> CGImage {
        let source = try #require(CGImageSourceCreateWithURL(Render.directory.appendingPathComponent("\(name).png") as CFURL, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    private struct Pair {
        let golden: CGImage
        let mine: CGImage
        let theirs: GoldenPixels
        let ours: GoldenPixels
        let map: GoldenPixels
        let share: Double
    }

    private func pair(_ c: Case) throws -> Pair {
        let golden = try #require(Goldens.golden(c.golden), "missing golden \(c.golden)")
        let mine = try render("moment_\(c.golden)", width: golden.width, height: golden.height, fontScale: c.fontScale, frozenAtMs: c.frozenAtMs, reduceMotion: c.frozenAtMs == nil)
        let theirs = try #require(GoldenPixels(golden))
        let ours = try #require(GoldenPixels(mine))
        let difference = try #require(ours.difference(from: theirs))
        return Pair(golden: golden, mine: mine, theirs: theirs, ours: ours, map: difference.map, share: difference.share)
    }

    private static let gold = (r: 0xFF, g: 0xC2, b: 0x3D)

    /// What stands on the gold, top to bottom: each run of rows that hold something clearly not
    /// sky (Sprig down to its cardigan, which is too near the gold to count, then every line of
    /// words), with how far it reaches to the left and right.
    private func bands(_ pixels: GoldenPixels) -> [(top: Int, bottom: Int, left: Int, right: Int)] {
        var out: [(top: Int, bottom: Int, left: Int, right: Int)] = []
        var open: (top: Int, left: Int, right: Int)?
        for y in 0..<pixels.height {
            let marked = (0..<pixels.width).filter { pixels.distance($0, y, from: Self.gold) > 60 }
            if let first = marked.first, let last = marked.last {
                open = (open?.top ?? y, min(open?.left ?? first, first), max(open?.right ?? last, last))
            } else if let band = open {
                out.append((band.top, y, band.left, band.right))
                open = nil
            }
        }
        if let band = open { out.append((band.top, pixels.height, band.left, band.right)) }
        return out
    }

    /// Each golden: few pixels apart, and for the still ones Sprig and every line of words in the
    /// same rows, so the same line breaks, Sprig the same size and all of it in the same place.
    @Test(arguments: cases)
    func matchesTheAndroidGolden(_ c: Case) throws {
        let pair = try pair(c)
        let row = Comparison(name: c.golden, android: pair.golden, ios: pair.mine, map: pair.map.image, share: pair.share)
        try Render.png(ComparisonRow(comparison: row, width: 412).padding(12).background(DaybreakColors.cream), width: 3 * 420 + 24, scale: 1.5, name: "moment_\(c.golden)-vs-android")
        #expect(pair.share < c.limit, "\(c.golden): \(pair.share * 100)% of pixels differ from the Android golden")
        guard c.frozenAtMs == nil else { return }

        let theirs = bands(pair.theirs)
        let ours = bands(pair.ours)
        try #require(ours.count == theirs.count, "\(c.golden): \(ours.count) bands of Sprig and words, the golden has \(theirs.count)")
        for (index, (mine, android)) in zip(ours, theirs).enumerated() {
            #expect(abs(mine.top - android.top) <= 2 && abs(mine.bottom - android.bottom) <= 2, "\(c.golden) band \(index): rows \(mine.top)..<\(mine.bottom), the golden \(android.top)..<\(android.bottom)")
            // Core Text sets the small words a little wider than Android's renderer: up to 4 pixels a side.
            #expect(abs(mine.left - android.left) <= 5 && abs(mine.right - android.right) <= 5, "\(c.golden) band \(index): columns \(mine.left)...\(mine.right), the golden \(android.left)...\(android.right)")
        }
    }

    /// One second in, the ring and the petals are where the golden has them: the moving frame is
    /// no further from its golden than the still frame is from its own, and along a line up and
    /// left from Sprig's middle the ring starts, ends and is coloured as on Android and as
    /// `MomentMotion` says.
    @Test func ringAndPetalsMatchTheAndroidGoldenAtOneSecond() throws {
        let still = try pair(Self.cases[0])
        let moving = try pair(Self.cases[4])
        #expect(moving.share < still.share + 0.001, "the ring and petals add \((moving.share - still.share) * 100)% of pixels apart")

        // The pop box on this screen: 260dp is 683 pixels, centred, 278dp down.
        let side = 683.0
        let centre = CGPoint(x: 1081 / 2, y: 730 + side / 2)
        let theirs = try #require(ring(moving.theirs, around: centre, isRing: ringWhite), "no ring in the golden")
        let ours = try #require(ring(moving.ours, around: centre, isRing: ringWhite), "no ring in the render")
        #expect(abs(ours.inner - theirs.inner) <= 1.5 && abs(ours.outer - theirs.outer) <= 1.5, "the ring spans \(ours.inner)...\(ours.outer) pixels from the middle, the golden \(theirs.inner)...\(theirs.outer)")
        #expect(apart(ours.colour, theirs.colour) <= 6, "the ring is \(ours.colour), the golden \(theirs.colour)")

        // `.ring` at 1000ms: a 200-unit ring with a 6-unit border, scaled about its middle.
        let reach = side / 260 * Self.ringScaleAtOneSecond
        #expect(abs(ours.inner - 94 * reach) <= 2 && abs(ours.outer - 100 * reach) <= 2, "the ring spans \(ours.inner)...\(ours.outer), the design \(94 * reach)...\(100 * reach)")
    }

    /// The pieces "Sprig evolves" takes from here, against that screen's golden one second in
    /// (`evolve_moving_font1.0`: Thicket in a 280dp box with a 220 ring of gold at 0.8): the ring
    /// is where Android has it and the same colour on the night sky.
    @Test func theEvolveRingMatchesTheAndroidGoldenAtOneSecond() throws {
        let golden = try #require(Goldens.golden("evolve_moving_font1.0"), "missing golden evolve_moving_font1.0")
        let theirs = try #require(GoldenPixels(golden))
        let night = theirs.colour(4, 4)
        // Sprig's box in the golden: 280dp is 735 pixels, centred, and its bottom edge is where the
        // cardigan is cut off, found down the middle column.
        let side = 735.0
        let bottom = try #require((1_000..<1_600).first { theirs.distance(540, $0, from: night) <= 6 }, "no end to Sprig in the golden")
        let clock = MomentClock(playing: true) { 1_000 }
        try Shot.page("moment_evolve_pieces", width: 1081 / Shot.scale, height: 1_051 / Shot.scale) {
            MomentSprig(form: .thicket, sizeDp: 280, designDp: MomentFit.evolveDp, ringDp: 220, ringColor: Sky.gold.opacity(0.8), clock: clock, glow: Sky.gold.opacity(0.25))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Sky.night)
        }
        let ours = try #require(GoldenPixels(image("moment_evolve_pieces")))
        // Gold over the night sky is redder than it is blue; the sky, Sprig and the white petals are not.
        let isRing = { (r: Int, _: Int, b: Int) in r > b + 15 }
        let android = try #require(ring(theirs, around: CGPoint(x: 1081 / 2, y: Double(bottom) - side / 2), isRing: isRing), "no ring in the golden")
        let mine = try #require(ring(ours, around: CGPoint(x: 1081 / 2, y: 1_051 / 2), isRing: isRing), "no ring in the render")
        #expect(abs(mine.inner - android.inner) <= 1.5 && abs(mine.outer - android.outer) <= 1.5, "the ring spans \(mine.inner)...\(mine.outer) pixels from the middle, the golden \(android.inner)...\(android.outer)")
        #expect(apart(mine.colour, android.colour) <= 6, "the ring is \(mine.colour), the golden \(android.colour)")
        let reach = side / 280 * Self.ringScaleAtOneSecond
        #expect(abs(mine.inner - 104 * reach) <= 2 && abs(mine.outer - 110 * reach) <= 2, "the ring spans \(mine.inner)...\(mine.outer), the design \(104 * reach)...\(110 * reach)")
    }

    /// `MomentMotion`'s ring scale 1000ms in, eased with CSS `ease-out`.
    private static let ringScaleAtOneSecond = MomentMotion.ringScale(CubicBezierEasing(0, 0, 0.58, 1).transform(MomentMotion.ringProgress(1_000)))

    private typealias RGB = (r: Int, g: Int, b: Int)

    private func apart(_ a: RGB, _ b: RGB) -> Int { max(abs(a.r - b.r), abs(a.g - b.g), abs(a.b - b.b)) }

    /// Where the ring is along a line up and to the left of `centre`, over open sky: how far out
    /// it starts and ends, in pixels, and its colour half-way.
    private func ring(_ pixels: GoldenPixels, around centre: CGPoint, isRing: (_ r: Int, _ g: Int, _ b: Int) -> Bool) -> (inner: Double, outer: Double, colour: RGB)? {
        let slope = 0.5.squareRoot()
        func colour(_ d: Double) -> RGB { pixels.colour(Int(centre.x - d * slope), Int(centre.y - d * slope)) }
        let hits = (400...800).map { Double($0) / 2 }.filter { d in
            let c = colour(d)
            return isRing(c.r, c.g, c.b)
        }
        guard let inner = hits.first, let outer = hits.last else { return nil }
        return (inner, outer, colour((inner + outer) / 2))
    }

    // MARK: MomentsPixelTest.kt

    /// Share of pixels in the pop box for which `match` holds.
    private func share(_ image: CGImage, _ match: (_ r: Int, _ g: Int, _ b: Int) -> Bool) throws -> Double {
        let pixels = try #require(GoldenPixels(image))
        var hit = 0
        var n = 0
        for y in 730..<1413 {
            for x in 199..<882 {
                let c = pixels.colour(x, y)
                if match(c.r, c.g, c.b) { hit += 1 }
                n += 1
            }
        }
        return Double(hit) / Double(n)
    }

    private let sprigPurple = { (r: Int, _: Int, b: Int) in b > r }
    /// Gold lightened by the 70% white ring (gold itself is `#FFC23D`, blue 61).
    private let ringWhite = { (r: Int, g: Int, b: Int) in r > 240 && g > 200 && b > 85 }

    @Test func sprigPopsInAndTheRingFades() throws {
        let before = try share(render("moment_pop_0ms", frozenAtMs: 0, reduceMotion: false), sprigPurple)
        let ring = try share(render("moment_pop_1000ms", frozenAtMs: 1_000, reduceMotion: false), ringWhite)
        let end = try render("moment_pop_end", frozenAtMs: MomentMotion.endMs, reduceMotion: false)
        let after = try share(end, sprigPurple)
        let ringAfter = try share(end, ringWhite)
        #expect(before < 0.01 && after > 0.15, "Sprig is not drawn before the pop (\(before)) and is after (\(after))")
        #expect(ring > ringAfter + 0.02, "the ring shows mid-moment (\(ring)) and is gone at the end (\(ringAfter))")
    }

    @Test func reduceMotionShowsSprigAtOnceWithNoRing() throws {
        let reduced = try render("moment_pop_reduced", frozenAtMs: 1_000, reduceMotion: true)
        let sprig = try share(reduced, sprigPurple)
        let ring = try share(reduced, ringWhite)
        let ringWithMotion = try share(render("moment_pop_1000ms", frozenAtMs: 1_000, reduceMotion: false), ringWhite)
        #expect(sprig > 0.15, "Sprig is there with no pop (\(sprig))")
        #expect(ring + 0.02 < ringWithMotion, "no ring with reduce motion (\(ring) vs \(ringWithMotion) with motion)")
    }

    // MARK: for the eye

    /// The pop, the ring and the petals through the moment, and the "Sprig evolves" pieces (the
    /// gold ring and the glow at 280) on the night sky.
    @Test func momentThroughTime() throws {
        let times = [0, 250, 400, 600, 850, 1_000, 1_500, 1_900, 3_000, MomentMotion.endMs]
        func frame(_ ms: Int, evolve: Bool) -> some View {
            let clock = MomentClock(playing: true) { ms }
            return VStack(spacing: 2) {
                Text("\(ms)ms").font(.system(size: 10, weight: .semibold)).foregroundStyle(DaybreakColors.faint)
                ZStack {
                    MomentPetals(clock: clock)
                    if evolve {
                        MomentSprig(form: .thicket, sizeDp: 280, designDp: MomentFit.evolveDp, ringDp: 220, ringColor: Sky.gold.opacity(0.8), clock: clock, glow: Sky.gold.opacity(0.25))
                    } else {
                        MomentSprig(form: .bloom, sizeDp: 260, designDp: MomentFit.celebrateDp, ringDp: 200, ringColor: DaybreakColors.white.opacity(0.7), clock: clock)
                    }
                }
                .frame(width: 390, height: 520)
                .background(evolve ? Sky.night : Sky.gold)
                .clipped()
            }
        }
        let sheet = VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) { ForEach(times, id: \.self) { frame($0, evolve: false) } }
            HStack(spacing: 6) { ForEach(times, id: \.self) { frame($0, evolve: true) } }
        }
        .padding(8)
        .background(DaybreakColors.cream)
        let rendered = try Render.png(sheet, width: Double(times.count) * 396 + 16, scale: 0.5, name: "moment-through-time")
        #expect(rendered.image.height > 0)
    }
}
