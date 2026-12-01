import KeptCore
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// On screen, Sprig really loses its colour as the countdown runs out (`saturate(1 → 0.25)`).
@MainActor
struct BreakFadePixelTests {
    /// Mean HSV saturation over Sprig's box (the overcast sky and cream hill behind it are near grey and stay so).
    private func sprigSaturation(_ left: Int) throws -> Double {
        let size = CGSize(width: 390, height: 844)
        try Shot.page("break_fade_\(left)", width: size.width, height: size.height) {
            BreakLockScreen(state: BreakFixtures.normal, secondsLeft: left, onCancel: {}, onConfirm: {})
        }
        let pixels = try #require(GoldenPixels(try LockShots.image("break_fade_\(left)")))
        let spot = BreakFrame.of(size: size, insets: WindowInsets(), fontScale: 1, displayScale: Shot.scale).spot
        let x0 = max(0, Int(Double(spot.sprigLeftDp) * Shot.scale)), x1 = min(pixels.width, Int(Double(spot.sprigLeftDp + spot.sprigDp) * Shot.scale))
        let y0 = max(0, Int(Double(spot.sprigTopDp) * Shot.scale)), y1 = min(pixels.height, Int(Double(spot.sprigTopDp + spot.sprigDp) * Shot.scale))
        var sum = 0.0
        var n = 0
        for x in stride(from: x0, to: x1, by: 3) {
            for y in stride(from: y0, to: y1, by: 3) {
                let c = pixels.colour(x, y)
                let high = Double(max(c.r, c.g, c.b)) / 255, low = Double(min(c.r, c.g, c.b)) / 255
                if high > 0 { sum += (high - low) / high }
                n += 1
            }
        }
        return sum / Double(n)
    }

    @Test func sprigLosesItsColourOverTheCountdown() throws {
        let full = try sprigSaturation(60)
        let half = try sprigSaturation(30)
        let drained = try sprigSaturation(0)
        #expect(half < full * 0.9 && drained < half * 0.8, "saturation \(full) → \(half) → \(drained)")
        // The plea fades with it.
        #expect(BreakFace.of(state: BreakFixtures.normal, secondsLeft: 60).voice == 1)
        #expect(abs(BreakFace.of(state: BreakFixtures.normal, secondsLeft: 0).voice - 0.35) < 1e-9)
        #expect(abs(BreakFace.of(state: BreakFixtures.normal, secondsLeft: 0).saturation - 0.25) < 1e-9)
        #expect(abs(BreakFace.of(state: BreakFixtures.normal, secondsLeft: 30).saturation - 0.625) < 1e-9)
    }
}
