import SwiftUI
import Testing
@testable import KeptUI

/// The Android `MotionAndHapticsTest`. Its two `Haptics.tickConstant` tests pick between Android
/// haptic constants by API level and have nothing to port.
@MainActor
struct MotionAndHapticsTests {
    @Test func animatorScaleZeroIsReduceMotion() {
        #expect(Motion.isReduced(0))
        #expect(!Motion.isReduced(0.5))
        #expect(!Motion.isReduced(1))
    }

    @Test func keptTweenIsTheSkyFadeAndSnapsWithReduceMotion() {
        #expect(Motion.skyMs == 700)
        #expect(Motion.riseMs == 800)
        #expect(keptTween(reduceMotion: false) == Animation.timingCurve(0.4, 0, 0.2, 1, duration: 0.7))
        #expect(keptTween(reduceMotion: false, durationMillis: Motion.riseMs, easing: Motion.RiseEasing) == Animation.timingCurve(0.3, 1.5, 0.5, 1, duration: 0.8))
        #expect(keptTween(reduceMotion: true) == nil)
        #expect(keptTween(reduceMotion: true, durationMillis: 200) == nil)
    }

    @Test func anEasingCurveRunsFromZeroToOneAndCanOvershoot() {
        #expect(FastOutSlowInEasing.transform(0) == 0)
        #expect(FastOutSlowInEasing.transform(1) == 1)
        #expect(abs(LinearEasing.transform(0.3) - 0.3) < 1e-6)
        // Material's standard curve is past halfway at the midpoint.
        #expect(abs(FastOutSlowInEasing.transform(0.5) - 0.7756) < 0.001)
        // The rise overshoots before it settles.
        #expect((1...99).map { Motion.RiseEasing.transform(Double($0) / 100) }.max() ?? 0 > 1.05)
    }

    @Test func reduceMotionFollowsTheThemeOverride() throws {
        struct Probe: View {
            @Environment(\.localReduceMotion) var reduceMotion
            var body: some View { (reduceMotion ? Color.red : Color.green).frame(width: 4, height: 4) }
        }
        func colour(_ view: some View) throws -> UInt32 {
            Pixels(try Render.png(view, width: 4, height: 4, scale: 1, name: "motion-probe").image, scale: 1).argb(x: 1, y: 1)
        }
        let red = try colour(Color.red.frame(width: 4, height: 4))
        let green = try colour(Color.green.frame(width: 4, height: 4))
        #expect(try colour(KeptTheme(reduceMotion: true) { Probe() }) == red)
        #expect(try colour(KeptTheme(reduceMotion: false) { Probe() }) == green)
        // An inner theme that sets nothing keeps the outer override.
        #expect(try colour(KeptTheme(reduceMotion: true) { KeptTheme { Probe() } }) == red)
    }

    @Test func hapticsDoNothingOnAMacAndDoNotCrashAnywhere() {
        let haptics = rememberHaptics()
        haptics.habitTicked()
        haptics.sprigHop()
    }
}
