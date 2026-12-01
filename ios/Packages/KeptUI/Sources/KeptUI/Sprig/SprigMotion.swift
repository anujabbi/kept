// Port of core/ui/sprig/SprigMotion.kt.

import Foundation
import KeptCore

/// Sprig's animation and touch state: a port of `this.s` and the frame loop in
/// `componentDidMount` / `handlers()` of `docs/design/daybreak/SprigA.dc.html`. The constants are
/// the design's. No view and no clock in here, so the rules are testable without a frame clock.
///
/// A class, not a struct: the view steps it every frame and a test hoists it to read it back.
public final class SprigMotion {
    private let random: () -> Double

    /// `random` draws the gap to the next blink, 0 up to (not including) 1.
    public init(random: @escaping () -> Double = { Double.random(in: 0..<1) }) {
        self.random = random
    }

    /// Seconds of animation time. Frozen while `still`.
    public var t = 0.0
    /// Follow: eased (`lx`, `ly`) toward the finger target (`tx`, `ty`), each in -1...1.
    public var lx = 0.0
    public var ly = 0.0
    public var tx = 0.0
    public var ty = 0.0
    /// Hop, 1 on a tap, decays to 0 in ~0.6s.
    public var hop = 0.0
    /// Tickle wobble, 1 on the third quick tap, fades over ~1.4s.
    public var tick = 0.0
    /// Petting, eased 0...1 toward `petting`.
    public var pet = 0.0
    public var petting = false
    public var isDown = false
    public var moved = 0.0
    public var taps = 0
    public var tapAt = Int.min / 2
    /// Seconds since the last touch. Over `sleepAfterS` an idle Sprig sleeps.
    public var idle = 0.0
    /// Seconds left of the current blink.
    public var blink = 0.0
    /// Seconds to the next blink.
    public var nextBlink = 2.5
    /// Reduce motion: no sway, hop or wobble; blinks, petting and sleep still happen.
    public var still = false

    public var asleepFromIdle: Bool { idle > Self.sleepAfterS }

    /// One frame. `dtSeconds` is capped at 50ms like the design's loop.
    public func step(_ dtSeconds: Double) {
        let dt = min(Self.maxDt, max(0, dtSeconds))
        if !still { t += dt }
        idle += dt
        let k = min(1, dt * Self.followEase)
        lx += (tx - lx) * k
        ly += (ty - ly) * k
        hop = still ? 0 : max(0, hop - dt * Self.hopDecay)
        tick = still ? 0 : max(0, tick - dt * Self.tickDecay)
        pet += ((petting ? 1 : 0) - pet) * min(1, dt * Self.petEase)
        nextBlink -= dt
        if nextBlink < 0 {
            blink = Self.blinkS
            nextBlink = Self.blinkMinS + random() * Self.blinkSpreadS
        }
        blink = max(0, blink - dt)
    }

    /// Finger down at `nowMs`: a hop (the caller plays the haptic), a tickle on the third quick tap.
    public func press(_ nowMs: Int) {
        isDown = true
        moved = 0
        idle = 0
        taps = nowMs - tapAt < Self.tripleTapMs ? taps + 1 : 1
        tapAt = nowMs
        if !still {
            hop = 1
            if taps >= 3 { tick = 1 }
        }
    }

    /// Pointer at (`fx`, `fy`), each 0...1 across Sprig's bounds; `dragPx` is how far it moved
    /// since the last event, in pixels (the design's `movementX + movementY`).
    public func move(fx: Double, fy: Double, dragPx: Double) {
        tx = min(max(fx * 2 - 1, -1), 1)
        ty = min(max(fy * 2 - 1.1, -1), 1)
        idle = 0
        if isDown {
            moved += dragPx
            if moved > Self.petDragPx { petting = true }
        }
    }

    /// Finger up or gone: stop petting and let the eyes drift back to centre.
    public func release() {
        isDown = false
        petting = false
        tx = 0
        ty = 0
    }

    /// An accessibility activation: hop without a pointer.
    public func poke() {
        idle = 0
        if !still { hop = 1 }
    }

    public static let maxDt = 0.05
    public static let followEase = 9.0
    public static let hopDecay = 1.7
    public static let tickDecay = 0.7
    public static let petEase = 5.0
    public static let blinkS = 0.13
    public static let blinkMinS = 2.0
    public static let blinkSpreadS = 3.5
    public static let tripleTapMs = 450
    public static let petDragPx = 20.0
    public static let sleepAfterS = 12.0
}

/// Every value the drawing needs for one frame: the port of `renderVals()`.
public struct SprigFrame: Equatable, Sendable {
    public var bodyDx: Double
    public var bodyDy: Double
    public var lean: Double
    public var scaleX: Double
    public var scaleY: Double
    public var armL: Double
    public var armR: Double
    public var sprout: Double
    public var eyesDx: Double
    public var eyesDy: Double
    public var eyeOpen: Bool
    public var eyeJoy: Bool
    public var eyeShut: Bool
    public var mouthSmile: Bool
    public var mouthOpen: Bool
    public var mouthFrown: Bool
    public var mouthFlat: Bool
    public var blush: Double
    public var brows: Bool
    public var tearAlpha: Double
    public var tearDy: Double
    public var zzz: Bool
    public var zDy: Double
    public var stage: Int
    public var outfit: SprigOutfit

    public init(
        bodyDx: Double, bodyDy: Double, lean: Double, scaleX: Double, scaleY: Double,
        armL: Double, armR: Double, sprout: Double,
        eyesDx: Double, eyesDy: Double,
        eyeOpen: Bool, eyeJoy: Bool, eyeShut: Bool,
        mouthSmile: Bool, mouthOpen: Bool, mouthFrown: Bool, mouthFlat: Bool,
        blush: Double, brows: Bool,
        tearAlpha: Double, tearDy: Double,
        zzz: Bool, zDy: Double,
        stage: Int, outfit: SprigOutfit
    ) {
        self.bodyDx = bodyDx
        self.bodyDy = bodyDy
        self.lean = lean
        self.scaleX = scaleX
        self.scaleY = scaleY
        self.armL = armL
        self.armR = armR
        self.sprout = sprout
        self.eyesDx = eyesDx
        self.eyesDy = eyesDy
        self.eyeOpen = eyeOpen
        self.eyeJoy = eyeJoy
        self.eyeShut = eyeShut
        self.mouthSmile = mouthSmile
        self.mouthOpen = mouthOpen
        self.mouthFrown = mouthFrown
        self.mouthFlat = mouthFlat
        self.blush = blush
        self.brows = brows
        self.tearAlpha = tearAlpha
        self.tearDy = tearDy
        self.zzz = zzz
        self.zDy = zDy
        self.stage = stage
        self.outfit = outfit
    }

    public var asleep: Bool { zzz }

    /// The pivot the body leans, squashes and stretches about, and the top of the body where the
    /// sprout is rooted, in the art's 120 × 120 units.
    public static let px = 60.0
    public static let py = 150.0
    public static let top = 36.0

    public static func of(pose: SprigPose, stage: Int, outfit: SprigOutfit, tear: Bool, s: SprigMotion) -> SprigFrame {
        let t = s.t
        let asleep = pose == .sleep || (pose == .idle && s.asleepFromIdle)
        let sad = pose == .droop && s.pet < 0.4
        let joy = !asleep && (pose == .cheer || s.pet > 0.35 || s.hop > 0.25 || s.tick > 0)
        let shut = asleep || s.blink > 0
        let br = sin(t * (asleep ? 1.1 : 2)) * (asleep ? 0.02 : 0.012)
        let arc = s.hop > 0 ? sin((1 - s.hop) * .pi) : 0
        let sq = s.hop > 0 ? sin((1 - s.hop) * .pi * 2) * 0.05 * s.hop : 0
        let wob = sin(t * 22) * 5 * s.tick
        let bounce = pose == .cheer ? -abs(sin(t * 5)) * 4 : 0
        let jy = -arc * 12 + bounce + (sad ? 4 : 0)
        let sway = sin(t * 2) * 4
        let aL: Double
        let aR: Double
        switch pose {
        case .cheer:
            aL = 150 + sin(t * 10) * 12
            aR = 150 - sin(t * 10) * 12
        case .guard:
            aL = 8
            aR = 138 + sin(t * 2) * 4
        case .wave:
            aL = sway
            aR = 140 + sin(t * 8) * 18
        case .droop:
            aL = -6
            aR = -6
        default:
            aL = sway + arc * 130 + s.pet * 30
            aR = -sway + arc * 130 + s.pet * 30
        }
        // Reduce motion keeps the eyes following the finger but not the body leaning.
        let lean = s.still ? 0 : s.lx * 3 + wob
        let showTear = tear && sad
        // A still Sprig shows the tear part-way down instead of falling.
        let ph = s.still ? 0.4 : (t * 0.55).truncatingRemainder(dividingBy: 1)
        return SprigFrame(
            bodyDx: s.still ? 0 : s.lx * 2.5, bodyDy: jy, lean: lean,
            scaleX: 1 - br - sq, scaleY: 1 + br + sq,
            armL: aL, armR: -aR,
            sprout: sin(t * 1.4) * 4 - (s.still ? 0 : s.lx * 7) + wob * 1.5 + (sad ? 32 : asleep ? 18 : 0),
            eyesDx: s.lx * 3.2, eyesDy: s.ly * 2.6 + (sad ? -1.5 : 0),
            eyeOpen: !shut && !joy, eyeJoy: joy, eyeShut: shut && !joy,
            mouthSmile: !joy && !sad && pose != .guard, mouthOpen: joy, mouthFrown: sad,
            mouthFlat: !joy && !sad && pose == .guard,
            blush: 0.55 + s.pet * 0.45, brows: sad,
            tearAlpha: !showTear ? 0 : ph < 0.8 ? min(1, ph * 6) : (1 - ph) / 0.2,
            tearDy: ph * 16,
            zzz: asleep, zDy: -(t * 5).truncatingRemainder(dividingBy: 8),
            stage: stage, outfit: outfit
        )
    }
}
