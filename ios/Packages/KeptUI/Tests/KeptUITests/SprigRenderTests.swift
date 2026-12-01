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
            let theirs = try #require(Pixels(box))
            let ours = try #require(Pixels(mine))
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
