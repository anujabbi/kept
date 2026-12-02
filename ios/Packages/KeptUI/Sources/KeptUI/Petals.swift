// Port of core/ui/Petals.kt.

import KeptCore
import SwiftUI

/// `petalFall`: `cubic-bezier(.2, .6, .4, 1)`, the same in every design file.
public enum PetalEasing {
    public static let a = 0.2
    public static let b = 0.6
    public static let c = 0.4
    public static let d = 1.0

    /// The eased value at `fraction` of the way through, as Compose's `CubicBezierEasing.transform`
    /// gives it: the curve's y where its x is `fraction`.
    public static func transform(_ fraction: Double) -> Double {
        guard fraction > 0, fraction < 1 else { return fraction }
        // x(u) rises with u for control x values inside 0...1, so bisection finds the one root.
        var low = 0.0
        var high = 1.0
        var u = fraction
        for _ in 0..<60 {
            u = (low + high) / 2
            let x = bezier(a, c, u)
            if abs(x - fraction) < 1e-12 { break }
            if x < fraction { low = u } else { high = u }
        }
        return bezier(b, d, u)
    }

    /// A cubic Bézier from 0 to 1 with control values `p1` and `p2`, at `u`.
    private static func bezier(_ p1: Double, _ p2: Double, _ u: Double) -> Double {
        let v = 1 - u
        return 3 * v * v * u * p1 + 3 * v * u * u * p2 + u * u * u
    }
}

/// The falling petals of `shower` (`.petal`), drawn at `elapsed` milliseconds into the moment and
/// clipped to this view's bounds. The recap and the two moments draw their petals with this; the
/// caller decides whether they play at all (reduce motion shows none).
///
/// `elapsed` is read each time the view's body runs, so the caller redraws it every frame: from a
/// `TimelineView`, or by reading an observable clock in the closure.
public struct Petals: View {
    private let shower: PetalShower
    private let elapsed: () -> Int

    public init(shower: PetalShower, elapsed: @escaping () -> Int) {
        self.shower = shower
        self.elapsed = elapsed
    }

    public var body: some View {
        let shower = shower
        let ms = elapsed()
        // A canvas draws nothing outside its bounds, which is the clip.
        Canvas { context, _ in
            let w = PetalShower.wDp
            let h = PetalShower.hDp
            for petal in shower.petals {
                guard let t = shower.progress(p: petal, ms: ms) else { continue }
                let e = PetalEasing.transform(t)
                var fallen = context
                fallen.translateBy(x: petal.xDp + w / 2, y: PetalShower.topDp + shower.fallDp * e + h / 2)
                fallen.rotate(by: .degrees(shower.turnDeg * e))
                fallen.translateBy(x: -w / 2, y: -h / 2)
                fallen.fill(Self.shape, with: .color(Color(argb: petal.colour).opacity(shower.alpha(t))))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// `border-radius: 8px 8px 8px 2px` on a 10 × 16 box: the bottom-left corner is the sharp one.
    /// Two 8s do not fit across a width of 10, so, as CSS and Android's round rect both do, every
    /// radius is scaled by the same 10 / 16: the corners come out 5, 5, 5 and 1.25.
    static let shape: Path = {
        let w = PetalShower.wDp
        let h = PetalShower.hDp
        let big = 8.0
        let sharp = 2.0
        let fit = min(1, w / (big + big), h / (big + big), w / (big + sharp), h / (big + sharp))
        let r = big * fit
        let s = sharp * fit
        var path = Path()
        path.move(to: CGPoint(x: r, y: 0))
        path.addLine(to: CGPoint(x: w - r, y: 0))
        path.addArc(center: CGPoint(x: w - r, y: r), radius: r, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: w, y: h - r))
        path.addArc(center: CGPoint(x: w - r, y: h - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        path.addLine(to: CGPoint(x: s, y: h))
        path.addArc(center: CGPoint(x: s, y: h - s), radius: s, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        path.addLine(to: CGPoint(x: 0, y: r))
        path.addArc(center: CGPoint(x: r, y: r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        path.closeSubpath()
        return path
    }()
}
