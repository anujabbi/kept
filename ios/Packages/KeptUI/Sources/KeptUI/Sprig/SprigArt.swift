// Port of core/ui/sprig/SprigArt.kt.

import KeptCore
import SwiftUI

/// Everything needed to draw one Sprig, still or animated.
public struct SprigSpec: Equatable, Sendable {
    public var form: SprigForm
    public var pose: SprigPose
    /// A wilted Sprig keeps its outfit, desaturated.
    public var wilted: Bool
    /// With `SprigPose.droop`, a tear falls from the left eye (Break only).
    public var tear: Bool
    /// Locked forms: the whole drawing, outfit included, as solid ink at this alpha.
    public var silhouetteAlpha: Double?
    /// How much colour the drawing keeps, 0 to 1, like CSS `saturate()`: the break screen fades
    /// Sprig from 1 to 0.25 over its countdown. `wilted` wins when both are set.
    public var saturation: Double

    public init(
        form: SprigForm = .sprig,
        pose: SprigPose = .idle,
        wilted: Bool = false,
        tear: Bool = false,
        silhouetteAlpha: Double? = nil,
        saturation: Double = 1
    ) {
        self.form = form
        self.pose = pose
        self.wilted = wilted
        self.tear = tear
        self.silhouetteAlpha = silhouetteAlpha
        self.saturation = saturation
    }
}

/// Colours from `SprigA.dc.html`. Where the design's hex is also a Daybreak token, the token is
/// used and the hex is in the comment.
enum SprigColors {
    /// `#8B7CF6`.
    static let body = LockPalette.rowDoneLine
    static let arm = Color(argb: 0xFF6B_5BE0)
    /// `#1E1B3C`.
    static let ink = DaybreakColors.ink
    static let stem = Color(argb: 0xFF21_8A52)
    /// `#2FA866`.
    static let leaf = DaybreakColors.greenBright
    static let leafLight = Color(argb: 0xFF5C_CB86)
    static let petal = Color(argb: 0xFFFF_8FB0)
    static let gold = Color(argb: 0xFFFF_D25E)
    static let blush = Color(argb: 0xFFFF_9EB5)
    static let tear = Color(argb: 0xFF7C_C4FF)
    /// `#4A3E86`, not SprigA's `#2B2760`: that is the night sky, so the cape vanished on the
    /// evolution screen (QA on PR #144). A gold `capeTrim` runs along its outer edges.
    static let cape = Color(argb: 0xFF4A_3E86)
    /// `#FFC23D`.
    static let capeTrim = Sky.gold
    static let capeStar = Color(argb: 0xFFFF_E9A8)
    static let cardigan = Color(argb: 0xFFFF_B84D)
    static let cardiganDark = Color(argb: 0xFFE0_952A)
    static let scarf = Color(argb: 0xFFFF_6F61)
    static let beard = Color(argb: 0xFFF1_EEFF)
}

/// How much colour a wilted Sprig keeps.
let wiltedSaturation = 0.2

private enum Paths {
    static let body = SVGPath.path("M16 160 V84 C16 52 34 34 60 34 C86 34 104 52 104 84 V160 Z")
    static let armL = SVGPath.path("M24 90 V110")
    static let armR = SVGPath.path("M96 90 V110")
    static let stem = SVGPath.path("M60 38 C60 30 61 24 60 17")
    static let leaf1 = SVGPath.path("M60 24 C50 24 44 18 44 10 C54 10 60 16 60 24 Z")
    static let leaf2 = SVGPath.path("M60 20 C70 20 77 14 77 6 C66 6 60 12 60 20 Z")
    static let cape = SVGPath.path("M20 66 Q2 112 2 160 H118 Q118 112 100 66 Z")
    /// The cape's two outer edges, for its gold trim.
    static let capeEdges = SVGPath.path("M20 66 Q2 112 2 160 M100 66 Q118 112 118 160")
    static let cardigan = SVGPath.path("M16 100 Q60 110 104 100 V160 H16 Z")
    static let cardiganHem = SVGPath.path("M16 100 Q60 110 104 100")
    static let scarf = SVGPath.path("M17 94 Q60 106 103 94")
    static let scarfTail = SVGPath.path("M78 100 L84 118")
    static let scarfStripes = SVGPath.path("M30 97 L35 98.5 M46 100 L51 101 M68 101 L73 100")
    static let joyL = SVGPath.path("M39 72 Q45 63 51 72")
    static let joyR = SVGPath.path("M69 72 Q75 63 81 72")
    static let shutL = SVGPath.path("M39 70 Q45 75 51 70")
    static let shutR = SVGPath.path("M69 70 Q75 75 81 70")
    static let tear = SVGPath.path("M45 75 C42.5 79 42 81 42 82.5 A3 3 0 0 0 48 82.5 C48 81 47.5 79 45 75 Z")
    static let beard = SVGPath.path("M44 86 Q48 99 60 104 Q72 99 76 86 Q68 91 60 89.5 Q52 91 44 86 Z")
    static let glassesBridge = SVGPath.path("M54 69 Q60 66 66 69")
    static let smile = SVGPath.path("M54 80 Q60 87 66 80")
    static let open = SVGPath.path("M53 79 Q60 93 67 79 Z")
    static let frown = SVGPath.path("M54 86 Q60 80 66 86")
    static let flat = SVGPath.path("M55 83 H65")
    static let browL = SVGPath.path("M38 62.5 Q43 61 50 57.5")
    static let browR = SVGPath.path("M82 62.5 Q77 61 70 57.5")
}

/// The design's clip: generous above and to the sides, the bottom edge of the box only.
private let clipRect = CGRect(x: -60, y: -80, width: 240, height: 200)

extension GraphicsContext {
    /// Draws a still Sprig scaled into `size`, centred. Works in a `Canvas` on screen and in one
    /// rendered to an image (the share card).
    public func drawSprig(spec: SprigSpec, size: CGSize) {
        let motion = SprigMotion()
        motion.still = true
        drawSprig(spec: spec, motion: motion, size: size)
    }

    /// Draws Sprig at one frame of `motion`.
    public func drawSprig(spec: SprigSpec, motion: SprigMotion, size: CGSize) {
        let frame = SprigFrame.of(
            pose: spec.pose, stage: SprigLook.stage(spec.form), outfit: SprigLook.outfit(spec.form), tear: spec.tear, s: motion
        )
        drawSprigFrame(frame: frame, size: size, wilted: spec.wilted, silhouetteAlpha: spec.silhouetteAlpha, saturation: spec.saturation)
    }

    /// The art is authored in a 120 × 120 box; the body runs below it and is clipped there.
    public func drawSprigFrame(
        frame: SprigFrame,
        size: CGSize,
        wilted: Bool = false,
        silhouetteAlpha: Double? = nil,
        saturation: Double = 1
    ) {
        let s = min(size.width, size.height) / 120
        let dx = (size.width - 120 * s) / 2
        let dy = (size.height - 120 * s) / 2
        var context = self
        context.translateBy(x: dx, y: dy)
        context.scaleBy(x: s, y: s)
        context.clip(to: Path(clipRect))
        if let silhouetteAlpha {
            // Every part is drawn in ink into one layer, so overlapping parts do not add up, and
            // the layer goes down at the silhouette's alpha.
            context.opacity *= min(max(silhouetteAlpha, 0), 1)
            context.drawLayer { layer in
                SprigPainter(context: layer, tone: .silhouette).drawUnits(frame)
            }
        } else if wilted {
            SprigPainter(context: context, tone: .saturation(wiltedSaturation)).drawUnits(frame)
        } else if saturation < 1 {
            SprigPainter(context: context, tone: .saturation(min(max(saturation, 0), 1))).drawUnits(frame)
        } else {
            SprigPainter(context: context, tone: .full).drawUnits(frame)
        }
    }
}

/// What the Android drawing does with a colour filter on a layer, done to each colour instead.
private enum SprigTone {
    case full
    /// Android's `ColorMatrix.setToSaturation`, which is also CSS `saturate()`. The matrix is
    /// linear and leaves alpha alone, so filtering each colour before it is drawn gives the same
    /// pixels as filtering the finished layer.
    case saturation(Double)
    /// Android's `ColorFilter.tint(ink, SrcIn)`: every part in ink, keeping its own alpha.
    case silhouette

    func callAsFunction(_ color: Color, alpha: Double, in environment: EnvironmentValues) -> Color {
        switch self {
        case .full:
            return alpha == 1 ? color : color.opacity(alpha)
        case .silhouette:
            return alpha == 1 ? SprigColors.ink : SprigColors.ink.opacity(alpha)
        case .saturation(let sat):
            let c = color.resolve(in: environment)
            let r = Double(c.red), g = Double(c.green), b = Double(c.blue)
            let grey = (0.213 * r + 0.715 * g + 0.072 * b) * (1 - sat)
            return Color(.sRGB, red: grey + sat * r, green: grey + sat * g, blue: grey + sat * b, opacity: Double(c.opacity) * alpha)
        }
    }
}

/// The drawing itself, in the art's units. Each helper mirrors one of the Android file's.
private struct SprigPainter {
    var context: GraphicsContext
    let tone: SprigTone

    // MARK: Transforms, each the Compose `DrawScope` one of the same name

    private func translate(_ dx: Double, _ dy: Double) -> SprigPainter {
        var copy = self
        copy.context.translateBy(x: dx, y: dy)
        return copy
    }

    /// Clockwise, in degrees, about `pivot`.
    private func rotate(_ degrees: Double, _ pivot: CGPoint) -> SprigPainter {
        var copy = self
        copy.context.translateBy(x: pivot.x, y: pivot.y)
        copy.context.rotate(by: .degrees(degrees))
        copy.context.translateBy(x: -pivot.x, y: -pivot.y)
        return copy
    }

    private func scale(_ x: Double, _ y: Double, _ pivot: CGPoint) -> SprigPainter {
        var copy = self
        copy.context.translateBy(x: pivot.x, y: pivot.y)
        copy.context.scaleBy(x: x, y: y)
        copy.context.translateBy(x: -pivot.x, y: -pivot.y)
        return copy
    }

    // MARK: Marks

    private func shading(_ color: Color, _ alpha: Double) -> GraphicsContext.Shading {
        .color(tone(color, alpha: alpha, in: context.environment))
    }

    private func fill(_ path: Path, _ color: Color, alpha: Double = 1) {
        context.fill(path, with: shading(color, alpha))
    }

    /// Compose's `Stroke` defaults: a miter join with a limit of 4.
    private func stroke(_ path: Path, _ color: Color, _ width: Double, alpha: Double = 1, round: Bool = true) {
        context.stroke(
            path, with: shading(color, alpha),
            style: StrokeStyle(lineWidth: width, lineCap: round ? .round : .butt, lineJoin: .miter, miterLimit: 4)
        )
    }

    private func ovalPath(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double) -> Path {
        Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
    }

    private func ellipse(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double, _ color: Color, alpha: Double = 1) {
        fill(ovalPath(cx, cy, rx, ry), color, alpha: alpha)
    }

    private func circle(_ color: Color, _ radius: Double, _ cx: Double, _ cy: Double, alpha: Double = 1) {
        fill(ovalPath(cx, cy, radius, radius), color, alpha: alpha)
    }

    /// One "z", its baseline's left end at (`x`, `baseline`), in the system's bold face as the
    /// design asks (`system-ui`, weight 700).
    private func z(size: Double, x: Double, baseline: Double) {
        let text = context.resolve(
            Text(verbatim: "z").font(.system(size: size, weight: .bold)).foregroundStyle(tone(SprigColors.ink, alpha: 1, in: context.environment))
        )
        let box = text.measure(in: CGSize(width: CGFloat.infinity, height: CGFloat.infinity))
        context.draw(text, in: CGRect(x: x, y: baseline - text.firstBaseline(in: box), width: box.width, height: box.height))
    }

    // MARK: The drawing

    func drawUnits(_ f: SprigFrame) {
        let outfit = f.outfit
        let pivot = CGPoint(x: SprigFrame.px, y: SprigFrame.py)
        let b = translate(f.bodyDx, f.bodyDy).rotate(f.lean, pivot).scale(f.scaleX, f.scaleY, pivot)
        // Starry cape and halo sit behind everything.
        if outfit == .star {
            b.fill(Paths.cape, SprigColors.cape)
            b.stroke(Paths.capeEdges, SprigColors.capeTrim, 1.5, round: false)
            b.circle(SprigColors.capeStar, 1.3, 10, 120)
            b.circle(SprigColors.capeStar, 1.1, 110, 104)
            b.circle(SprigColors.capeStar, 1.4, 108, 134)
            b.stroke(ovalPath(60, 27, 17, 4.5), SprigColors.gold, 2.8, round: false)
        }
        b.rotate(f.armL, CGPoint(x: 24, y: 90)).stroke(Paths.armL, SprigColors.arm, 12)
        b.rotate(f.armR, CGPoint(x: 96, y: 90)).stroke(Paths.armR, SprigColors.arm, 12)
        b.rotate(f.sprout, CGPoint(x: SprigFrame.px, y: SprigFrame.top)).drawSprout(f.stage)
        b.fill(Paths.body, SprigColors.body)
        if outfit == .sweater || outfit == .both {
            b.fill(Paths.cardigan, SprigColors.cardigan)
            b.stroke(Paths.cardiganHem, SprigColors.cardiganDark, 3, round: false)
            b.circle(SprigColors.cardiganDark, 1.6, 60, 114)
            b.circle(SprigColors.cardiganDark, 1.6, 60, 120)
        }
        if outfit == .scarf || outfit == .both {
            b.stroke(Paths.scarf, SprigColors.scarf, 9)
            b.stroke(Paths.scarfTail, SprigColors.scarf, 7)
            b.stroke(Paths.scarfStripes, .white, 2, alpha: 0.7)
        }
        if outfit == .crown { b.drawCrown() }
        b.ellipse(33, 81, 6.5, 4.2, SprigColors.blush, alpha: f.blush)
        b.ellipse(87, 81, 6.5, 4.2, SprigColors.blush, alpha: f.blush)
        b.translate(f.eyesDx, f.eyesDy).drawEyes(f)
        if outfit == .sage {
            b.fill(Paths.beard, SprigColors.beard)
            for cx in [45.0, 75.0] {
                b.circle(.white, 9, cx, 70, alpha: 0.18)
                b.stroke(ovalPath(cx, 70, 9, 9), SprigColors.ink, 2.2, round: false)
            }
            b.stroke(Paths.glassesBridge, SprigColors.ink, 2.2, round: false)
        }
        if f.mouthSmile { b.stroke(Paths.smile, SprigColors.ink, 2.6) }
        if f.mouthOpen { b.fill(Paths.open, SprigColors.ink) }
        if f.mouthFrown { b.stroke(Paths.frown, SprigColors.ink, 2.6) }
        if f.mouthFlat { b.stroke(Paths.flat, SprigColors.ink, 2.6) }
        if f.brows {
            b.stroke(Paths.browL, SprigColors.ink, 2.4)
            b.stroke(Paths.browR, SprigColors.ink, 2.4)
        }
        if f.zzz {
            z(size: 11, x: 90, baseline: 40 + f.zDy)
            z(size: 8, x: 99, baseline: 30 + f.zDy)
        }
    }

    private func drawSprout(_ stage: Int) {
        stroke(Paths.stem, SprigColors.stem, 3)
        if stage < 1 { circle(SprigColors.leaf, 3, 60, 16) }
        if stage >= 1 { fill(Paths.leaf1, SprigColors.leaf) }
        if stage >= 2 { fill(Paths.leaf2, SprigColors.leafLight) }
        if stage >= 3 {
            circle(SprigColors.petal, 4, 60, 9)
            circle(SprigColors.petal, 4, 55, 13)
            circle(SprigColors.petal, 4, 65, 13)
            circle(SprigColors.gold, 2.6, 60, 13)
        }
    }

    private func drawCrown() {
        func leaf(_ cx: Double, _ cy: Double, _ deg: Double, _ color: Color) {
            rotate(deg, CGPoint(x: cx, y: cy)).ellipse(cx, cy, 7, 3.6, color)
        }
        leaf(31, 52, -58, SprigColors.leaf)
        leaf(42, 42, -35, SprigColors.leafLight)
        leaf(60, 37.5, 0, SprigColors.leaf)
        leaf(78, 42, 35, SprigColors.leafLight)
        leaf(89, 52, 58, SprigColors.leaf)
        circle(SprigColors.petal, 2.6, 60, 38)
    }

    private func drawEyes(_ f: SprigFrame) {
        if f.eyeOpen {
            circle(SprigColors.ink, 5.2, 45, 70)
            circle(SprigColors.ink, 5.2, 75, 70)
            circle(.white, 1.7, 46.8, 68)
            circle(.white, 1.7, 76.8, 68)
        }
        if f.eyeJoy {
            stroke(Paths.joyL, SprigColors.ink, 3)
            stroke(Paths.joyR, SprigColors.ink, 3)
        }
        if f.eyeShut {
            stroke(Paths.shutL, SprigColors.ink, 3)
            stroke(Paths.shutR, SprigColors.ink, 3)
        }
        if f.tearAlpha > 0 {
            let fallen = translate(0, f.tearDy)
            fallen.fill(Paths.tear, SprigColors.tear, alpha: f.tearAlpha)
            fallen.circle(.white, 0.9, 44, 81.5, alpha: f.tearAlpha)
        }
    }
}
