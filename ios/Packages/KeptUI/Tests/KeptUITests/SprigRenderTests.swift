import KeptCore
import SwiftUI
import Testing
@testable import KeptUI

/// Renders Sprig to PNGs (in `$KEPT_RENDER_DIR`) to look at beside the Android goldens, and holds
/// the still frames to those goldens pixel by pixel.
@MainActor
struct SprigRenderTests {
    /// The cases of the Android `SprigScreenshotTest`, by golden name.
    static let goldenCases: [(name: String, spec: SprigSpec)] =
        SprigForm.allCases.map { ("form_\(name($0))_idle", SprigSpec(form: $0, pose: .idle)) }
        + SprigPose.allCases.map { ("pose_\(name($0))_bloom", SprigSpec(form: .bloom, pose: $0)) }
        + [
            ("pose_droop_tear_bloom", SprigSpec(form: .bloom, pose: .droop, tear: true)),
            ("wilted_thicket", SprigSpec(form: .thicket, pose: .droop, wilted: true)),
        ]
        + SprigForm.allCases.map { ("silhouette_\(name($0))", SprigSpec(form: $0, pose: .idle, silhouetteAlpha: 0.2)) }

    static func name(_ form: SprigForm) -> String { form.displayName.lowercased() }
    static func name(_ pose: SprigPose) -> String { "\(pose)" }

    /// Every form in every pose, still, as the reduce-motion goldens are.
    @Test func everyFormInEveryPose() throws {
        for (index, forms) in [Array(SprigForm.allCases.prefix(4)), Array(SprigForm.allCases.suffix(3))].enumerated() {
            let sheet = Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(forms, id: \.self) { form in
                    GridRow {
                        ForEach(SprigPose.allCases, id: \.self) { pose in
                            Cell(label: "\(Self.name(form)) \(Self.name(pose))", side: 150) { context, size in
                                context.drawSprig(spec: SprigSpec(form: form, pose: pose, tear: pose == .droop), size: size)
                            }
                        }
                    }
                }
            }
            .padding(12)
            .background(DaybreakColors.cream)
            let rendered = try Render.png(sheet, width: 6 * 158 + 16, scale: 1.5, name: "sprig-forms-poses-\(index + 1)")
            #expect(rendered.image.width == Int((6.0 * 158 + 16) * 1.5))
        }
    }

    /// Wilted, the locked silhouettes and the break screen's fading colour.
    @Test func wiltedSilhouetteAndSaturation() throws {
        let saturations: [Double] = [1, 0.75, 0.5, 0.25, 0]
        let sheet = VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ForEach(SprigForm.allCases, id: \.self) { form in
                    Cell(label: "wilted \(Self.name(form))", side: 130) { context, size in
                        context.drawSprig(spec: SprigSpec(form: form, pose: .droop, wilted: true), size: size)
                    }
                }
            }
            HStack(spacing: 8) {
                ForEach(SprigForm.allCases, id: \.self) { form in
                    Cell(label: "silhouette 0.16 \(Self.name(form))", side: 130) { context, size in
                        context.drawSprig(spec: SprigSpec(form: form, pose: .idle, silhouetteAlpha: 0.16), size: size)
                    }
                }
            }
            HStack(spacing: 8) {
                ForEach(saturations, id: \.self) { saturation in
                    Cell(label: "break, saturation \(saturation)", side: 130) { context, size in
                        context.drawSprig(spec: SprigSpec(form: .thicket, pose: .droop, tear: true, saturation: saturation), size: size)
                    }
                }
                Cell(label: "silhouette 0.22 on night", side: 130, ground: Sky.night) { context, size in
                    context.drawSprig(spec: SprigSpec(form: .celestial, pose: .idle, silhouetteAlpha: 0.22), size: size)
                }
            }
        }
        .padding(12)
        .background(DaybreakColors.cream)
        let rendered = try Render.png(sheet, width: 7 * 138 + 16, scale: 1.5, name: "sprig-variants")
        #expect(rendered.image.height > 0)
    }

    /// Frames from a moving Sprig: through a hop, tickled, petted, following a finger, asleep.
    @Test func framesInMotion() throws {
        func cell(_ label: String, form: SprigForm = .bloom, pose: SprigPose = .idle, tear: Bool = false, _ act: (SprigMotion) -> Void) -> some View {
            let motion = SprigMotion { 0.5 }
            act(motion)
            let frame = SprigFrame.of(pose: pose, stage: SprigLook.stage(form), outfit: SprigLook.outfit(form), tear: tear, s: motion)
            // 60pt of headroom: a hop leaves the 120-unit box.
            return Cell(label: label, side: 150, headroom: 60) { context, size in
                context.drawSprigFrame(frame: frame, size: size)
            }
        }
        func run(_ motion: SprigMotion, _ seconds: Double) {
            var left = seconds
            while left > 0 {
                motion.step(min(1.0 / 60, left))
                left -= 1.0 / 60
            }
        }
        let sheet = VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                cell("hop +0.10s") { $0.press(0); run($0, 0.10) }
                cell("hop +0.20s") { $0.press(0); run($0, 0.20) }
                cell("hop +0.30s (top)") { $0.press(0); run($0, 0.30) }
                cell("hop +0.45s") { $0.press(0); run($0, 0.45) }
                cell("hop +0.60s (down)") { $0.press(0); run($0, 0.60) }
            }
            HStack(spacing: 8) {
                cell("celestial hop top", form: .celestial) { $0.press(0); run($0, 0.30) }
                cell("cheer +0.31s", pose: .cheer) { run($0, 0.31) }
                cell("tickle +0.07s") { $0.press(0); $0.press(100); $0.press(200); run($0, 0.07) }
                cell("petted 1s") { $0.press(0); $0.move(fx: 0.5, fy: 0.5, dragPx: 30); run($0, 1) }
                cell("follow top right") { $0.move(fx: 1, fy: 0, dragPx: 0); run($0, 1) }
            }
            HStack(spacing: 8) {
                cell("asleep after 12.5s") { run($0, 12.5) }
                cell("blink at 2.55s") { run($0, 2.55) }
                cell("wave +0.2s", form: .bud, pose: .wave) { run($0, 0.2) }
                cell("guard +0.8s", form: .grove, pose: .guard) { run($0, 0.8) }
                cell("tear falling +1.2s", pose: .droop, tear: true) { run($0, 1.2) }
            }
        }
        .padding(12)
        .background(DaybreakColors.cream)
        let rendered = try Render.png(sheet, width: 5 * 158 + 16, scale: 1.5, name: "sprig-motion")
        #expect(rendered.image.height > 0)
    }

    /// The view itself: live at 240pt (the first frame of its clock), still at 72pt, a silhouette,
    /// and a wide and a tall frame, which centre the art's square box.
    @Test func theViewAtItsSizes() throws {
        let sheet = HStack(alignment: .bottom, spacing: 12) {
            SprigView(form: .thicket, pose: .cheer).frame(width: 240, height: 240).background(DaybreakColors.white)
            SprigView(form: .ancient, pose: .idle).frame(width: 72, height: 72).background(DaybreakColors.white)
            SprigView(form: .grove, pose: .idle, silhouetteAlpha: 0.16).frame(width: 72, height: 72).background(DaybreakColors.white)
            SprigView(form: .bud, pose: .wave).frame(width: 200, height: 120).background(DaybreakColors.white)
            SprigView(form: .bud, pose: .wave).frame(width: 120, height: 200).background(DaybreakColors.white)
        }
        .padding(.top, 60)
        .padding(12)
        .background(DaybreakColors.cream)
        let rendered = try Render.png(sheet, width: 240 + 72 + 72 + 200 + 120 + 4 * 12 + 24, scale: 2, name: "sprig-view")
        #expect(rendered.image.height > 0)
    }

    /// Each still frame beside its Android golden, with where the two differ. The same shapes
    /// drawn by two renderers differ along their edges by a pixel's worth of anti-aliasing, so the
    /// bar is the share of pixels clearly apart; a wrong path, colour, angle or layer fails it.
    @Test func stillFramesMatchTheAndroidGoldens() throws {
        var rows: [Comparison] = []
        for (name, spec) in Self.goldenCases {
            let golden = try #require(Goldens.golden("sprig_\(name)"), "missing golden sprig_\(name)")
            // The golden is a 240dp white box, 20dp in and 55dp down (the label and its padding).
            let box = try #require(golden.cropping(to: CGRect(x: 79, y: 144, width: 630, height: 630)))
            let mine = try #require(ImageRenderer.image(
                Canvas { context, size in context.drawSprig(spec: spec, size: size) }.frame(width: 240, height: 240).background(DaybreakColors.white),
                scale: Goldens.density
            ))
            #expect(mine.width == 630 && mine.height == 630)
            let theirs = try #require(GoldenPixels(box))
            let ours = try #require(GoldenPixels(mine))
            let difference = try #require(ours.difference(from: theirs))
            rows.append(Comparison(name: name, android: box, ios: mine, map: difference.map.image, share: difference.share))
            // "z z" is set in each system's own bold face, so the sleeping frame gets more room.
            let limit = spec.pose == .sleep ? 0.002 : 0.001
            #expect(difference.share < limit, "\(name): \(difference.share * 100)% of pixels differ from the Android golden")
        }
        for (index, chunk) in stride(from: 0, to: rows.count, by: 6).map({ Array(rows[$0..<min($0 + 6, rows.count)]) }).enumerated() {
            let sheet = VStack(alignment: .leading, spacing: 10) {
                Text("Android golden · iOS · where they differ").font(.system(size: 12, weight: .semibold))
                ForEach(chunk, id: \.name) { ComparisonRow(comparison: $0) }
            }
            .padding(12)
            .background(DaybreakColors.cream)
            try Render.png(sheet, width: 3 * 208 + 24, scale: 1.5, name: "sprig-vs-android-\(index + 1)")
        }
    }

    /// Sprig as the Android screens show it, at their sizes and on their skies: the moments, the
    /// collection hero, the recap, the break screen at full and drained colour, and the lock
    /// screen. Sprig is found in each golden by its body colour, the same Sprig is drawn here at
    /// the size that fits best, and every pixel fully inside the drawing is compared, down to
    /// where the screen's hill or the box's bottom edge cuts it off.
    @Test func sprigOnTheAndroidScreens() throws {
        let cases: [(golden: String, spec: SprigSpec, dp: ClosedRange<Double>)] = [
            ("celebrate_font1.0", SprigSpec(form: .bloom, pose: .cheer), 260...260),
            ("evolve_bud_font1.0", SprigSpec(form: .bud, pose: .cheer), 280...280),
            ("evolve_thicket_font1.0", SprigSpec(form: .thicket, pose: .cheer), 280...280),
            ("evolve_grove_font1.0", SprigSpec(form: .grove, pose: .cheer), 280...280),
            ("evolve_ancient_font1.0", SprigSpec(form: .ancient, pose: .cheer), 280...280),
            ("evolve_celestial_font1.0", SprigSpec(form: .celestial, pose: .cheer), 280...280),
            ("collection_day12_font1.0", SprigSpec(form: .bloom, pose: .wave), 150...200),
            ("collection_day100_font1.0", SprigSpec(form: .celestial, pose: .wave), 150...200),
            ("recap_kept_font1.0", SprigSpec(form: .bloom, pose: .cheer), 110...250),
            ("recap_slipped_font1.0", SprigSpec(form: .sprig, pose: .droop), 110...250),
            ("break_60s_font1.0", SprigSpec(form: .bloom, pose: .droop, tear: true), 170...230),
            ("break_0s_font1.0", SprigSpec(form: .bloom, pose: .droop, tear: true, saturation: 0.25), 170...230),
            ("lock_0of2_font1.0", SprigSpec(form: .bloom, pose: .guard), 150...180),
            ("lock_night_font1.0", SprigSpec(form: .bloom, pose: .sleep), 150...180),
        ]
        var rows: [Comparison] = []
        for (name, spec, dp) in cases {
            let golden = try #require(Goldens.golden(name), "missing golden \(name)")
            let theirs = try #require(GoldenPixels(golden))
            // The body colour, drained as the spec drains it.
            let grey = (0.213 * 0x8B + 0.715 * 0x7C + 0.072 * 0xF6) * (1 - spec.saturation)
            let body = (r: Int((grey + spec.saturation * 0x8B).rounded()), g: Int((grey + spec.saturation * 0x7C).rounded()), b: Int((grey + spec.saturation * 0xF6).rounded()))
            let found = try #require(theirs.sprigBody(body), "no Sprig found in \(name)")
            let drop = spec.pose == .droop ? 4.0 : 0

            /// This Sprig at `pixels` across, where it sits best on the golden, and how well.
            func fit(_ pixels: Int) throws -> (ours: GoldenPixels, dx: Int, dy: Int, side: Double, score: Double) {
                let side = Double(pixels) / Goldens.density
                let mine = try #require(ImageRenderer.image(Canvas { context, size in context.drawSprig(spec: spec, size: size) }.frame(width: side, height: side), scale: Goldens.density))
                let ours = try #require(GoldenPixels(mine, clear: true))
                let unit = Double(pixels) / 120
                let x = Int((found.middle - 60 * unit).rounded())
                let y = Int((Double(found.top) - (34 + drop) * unit).rounded())
                // A sample of the sprout, the dome and the eyes, which are above any hill.
                var samples: [(x: Int, y: Int, colour: (r: Int, g: Int, b: Int))] = []
                for row in stride(from: Int(4 * unit), to: Int(62 * unit), by: 4) {
                    for column in stride(from: 0, to: ours.width, by: 4) where ours.alpha(column, row) == 255 {
                        samples.append((column, row, ours.colour(column, row)))
                    }
                }
                var best = (dx: x, dy: y, score: Double.infinity)
                for dy in y - 3...y + 3 {
                    for dx in x - 2...x + 2 {
                        var apart = 0
                        var compared = 0
                        for sample in samples where sample.y + dy >= 0 && sample.y + dy < theirs.height && sample.x + dx >= 0 && sample.x + dx < theirs.width {
                            compared += 1
                            if theirs.distance(sample.x + dx, sample.y + dy, from: sample.colour) > 40 { apart += 1 }
                        }
                        let score = Double(apart) / Double(max(compared, 1))
                        if score < best.score { best = (dx, dy, score) }
                    }
                }
                return (ours, best.dx, best.dy, side, best.score)
            }
            // The body's width in the golden is at most 88 units of it, and not much less.
            let least = Int((Double(found.width) / 88 * 120).rounded(.down))
            var best = try fit(least)
            for pixels in least + 1...least + 8 {
                let candidate = try fit(pixels)
                if candidate.score < best.score { best = candidate }
            }
            let ours = best.ours
            #expect(dp.contains(best.side.rounded()), "\(name): Sprig is \(best.side)dp, the inventory says \(dp)")

            // Down from the top, as far as the rows still show Sprig and not the hill in front of it.
            func apart(_ row: Int) -> (apart: Int, compared: Int) {
                guard row + best.dy >= 0, row + best.dy < theirs.height else { return (0, 0) }
                var apart = 0
                var compared = 0
                for column in 0..<ours.width where ours.alpha(column, row) == 255 && column + best.dx >= 0 && column + best.dx < theirs.width {
                    compared += 1
                    if theirs.distance(column + best.dx, row + best.dy, from: ours.colour(column, row)) > 40 { apart += 1 }
                }
                return (apart, compared)
            }
            var total = (apart: 0, compared: 0)
            var bottom = 0
            while bottom < ours.height {
                let row = apart(bottom)
                if bottom > ours.height * 4 / 10, Double(row.apart) > Double(row.compared) * 0.1 { break }
                total = (total.apart + row.apart, total.compared + row.compared)
                bottom += 1
            }
            let share = Double(total.apart) / Double(max(total.compared, 1))
            #expect(total.compared > 2_000, "\(name): pixels compared")
            #expect(share < 0.004, "\(name): \(share * 100)% of Sprig's pixels differ from the Android golden")

            // For the eye: the golden's crop, and this Sprig on the golden's own sky.
            let margin = Double(ours.width) / 10
            let reach = CGRect(x: best.dx, y: best.dy, width: ours.width, height: ours.height)
                .insetBy(dx: -margin, dy: -margin).intersection(CGRect(x: 0, y: 0, width: golden.width, height: golden.height)).integral
            let crop = try #require(golden.cropping(to: reach))
            let sky = theirs.colour(min(theirs.width - 1, max(0, best.dx + ours.width / 2)), max(0, best.dy - Int(margin / 2)))
            let side = best.side
            let origin = CGPoint(x: (Double(best.dx) - reach.minX) / Goldens.density, y: (Double(best.dy) - reach.minY) / Goldens.density)
            let onSky = try #require(ImageRenderer.image(
                Canvas { context, _ in
                    var context = context
                    context.translateBy(x: origin.x, y: origin.y)
                    context.drawSprig(spec: spec, size: CGSize(width: side, height: side))
                }
                .frame(width: reach.width / Goldens.density, height: reach.height / Goldens.density)
                .background(Color(.sRGB, red: Double(sky.r) / 255, green: Double(sky.g) / 255, blue: Double(sky.b) / 255)),
                scale: Goldens.density
            ))
            let rowsCompared = "\(bottom * 120 / ours.height) of 120 units down"
            rows.append(Comparison(name: "\(name) (\(String(format: "%.1f", side))dp, compared \(rowsCompared))", android: crop, ios: onSky, map: nil, share: share))
        }
        for (index, chunk) in stride(from: 0, to: rows.count, by: 5).map({ Array(rows[$0..<min($0 + 5, rows.count)]) }).enumerated() {
            let sheet = VStack(alignment: .leading, spacing: 10) {
                Text("On the Android screen · the same Sprig drawn here").font(.system(size: 12, weight: .semibold))
                ForEach(chunk, id: \.name) { ComparisonRow(comparison: $0, width: 240) }
            }
            .padding(12)
            .background(DaybreakColors.cream)
            try Render.png(sheet, width: 2 * 248 + 24, scale: 1.5, name: "sprig-on-screens-\(index + 1)")
        }
    }

    /// Captures from the reference phone, where Sprig is moving, beside the still frame of the
    /// same form and pose drawn here at the same size. For the eye only: the phone's Sprig is
    /// caught mid-sway, mid-wave or mid-bounce, so the two are not expected to match to the pixel.
    @Test func besideThePhoneCaptures() throws {
        let cases: [(shot: String, spec: SprigSpec)] = [
            ("onb0_welcome", SprigSpec(form: .bud, pose: .wave)),
            ("collection", SprigSpec(form: .bloom, pose: .wave)),
            ("evolve", SprigSpec(form: .thicket, pose: .cheer)),
            ("moment_promise_kept", SprigSpec(form: .bloom, pose: .cheer)),
            ("recap_kept", SprigSpec(form: .thicket, pose: .cheer)),
            ("home_done", SprigSpec(form: .bloom, pose: .cheer)),
            ("lock_open", SprigSpec(form: .bloom, pose: .cheer)),
            ("lock_night", SprigSpec(form: .bloom, pose: .sleep)),
        ]
        var rows: [Comparison] = []
        for (name, spec) in cases {
            let shot = try #require(Goldens.shot(name), "missing capture \(name)")
            let theirs = try #require(GoldenPixels(shot))
            let found = try #require(theirs.sprigBody((r: 0x8B, g: 0x7C, b: 0xF6)), "no Sprig found in \(name)")
            let unit = Double(found.width + 1) / 88
            let side = unit * 120 / Goldens.density
            let box = CGRect(x: found.middle - 60 * unit, y: Double(found.top) - 34 * unit, width: 120 * unit, height: 120 * unit)
            let reach = box.insetBy(dx: -14 * unit, dy: -14 * unit).intersection(CGRect(x: 0, y: 0, width: shot.width, height: shot.height)).integral
            let crop = try #require(shot.cropping(to: reach))
            let sky = theirs.colour(Int(box.midX), max(0, Int(box.minY - 6 * unit)))
            let origin = CGPoint(x: (box.minX - reach.minX) / Goldens.density, y: (box.minY - reach.minY) / Goldens.density)
            let mine = try #require(ImageRenderer.image(
                Canvas { context, _ in
                    var context = context
                    context.translateBy(x: origin.x, y: origin.y)
                    context.drawSprig(spec: spec, size: CGSize(width: side, height: side))
                }
                .frame(width: reach.width / Goldens.density, height: reach.height / Goldens.density)
                .background(Color(.sRGB, red: Double(sky.r) / 255, green: Double(sky.g) / 255, blue: Double(sky.b) / 255)),
                scale: Goldens.density
            ))
            rows.append(Comparison(name: "\(name) (about \(Int(side.rounded()))dp)", android: crop, ios: mine, map: nil, share: 0))
        }
        for (index, chunk) in stride(from: 0, to: rows.count, by: 4).map({ Array(rows[$0..<min($0 + 4, rows.count)]) }).enumerated() {
            let sheet = VStack(alignment: .leading, spacing: 10) {
                Text("On the phone, moving · the still frame drawn here").font(.system(size: 12, weight: .semibold))
                ForEach(chunk, id: \.name) { ComparisonRow(comparison: $0, width: 240, measured: false) }
            }
            .padding(12)
            .background(DaybreakColors.cream)
            try Render.png(sheet, width: 2 * 248 + 24, scale: 1.5, name: "sprig-beside-phone-\(index + 1)")
        }
    }
}

/// One Sprig drawing in a white box with a caption, like the Android golden's frame.
private struct Cell: View {
    let label: String
    let side: Double
    var headroom: Double = 0
    var ground: Color = DaybreakColors.white
    let draw: (GraphicsContext, CGSize) -> Void

    var body: some View {
        let side = side
        let headroom = headroom
        let draw = draw
        VStack(spacing: 4) {
            Text(label).font(.system(size: 10, weight: .semibold)).foregroundStyle(DaybreakColors.faint).lineLimit(1)
            Canvas { context, _ in
                var context = context
                context.translateBy(x: 0, y: headroom)
                draw(context, CGSize(width: side, height: side))
            }
            .frame(width: side, height: side + headroom)
            .background(ground)
        }
    }
}
