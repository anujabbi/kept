// Port of core/ui/Motion.kt.

import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

extension EnvironmentValues {
    /// Set by `KeptTheme(reduceMotion:)`; nil follows the system setting.
    @Entry public var keptReduceMotionOverride: Bool? = nil

    /// Reduce motion. When it is on Daybreak plays no orchestrated motion: skies and Sprig snap to
    /// their new state instead of animating. It is the system's Reduce Motion setting unless
    /// `KeptTheme(reduceMotion:)` overrides it, as tests do.
    public var localReduceMotion: Bool { keptReduceMotionOverride ?? accessibilityReduceMotion }
}

/// A `cubic-bezier(a, b, c, d)` timing curve, as the Android easings are written.
public struct CubicBezierEasing: Equatable, Sendable {
    public let a: Double
    public let b: Double
    public let c: Double
    public let d: Double

    public init(_ a: Double, _ b: Double, _ c: Double, _ d: Double) {
        self.a = a
        self.b = b
        self.c = c
        self.d = d
    }

    /// The curve as a SwiftUI animation lasting `durationMillis`.
    public func animation(durationMillis: Int) -> Animation {
        .timingCurve(a, b, c, d, duration: Double(durationMillis) / 1000)
    }

    /// The eased value for a linear `fraction` from 0 to 1, for motion driven by a clock. It can
    /// leave 0...1 when the curve overshoots.
    public func transform(_ fraction: Double) -> Double {
        guard fraction > 0, fraction < 1 else { return min(max(fraction, 0), 1) }
        func bezier(_ t: Double, _ p1: Double, _ p2: Double) -> Double {
            let u = 1 - t
            return 3 * u * u * t * p1 + 3 * u * t * t * p2 + t * t * t
        }
        // x(t) rises with t for control points in 0...1, so the t for this fraction is bisected.
        var low = 0.0
        var high = 1.0
        for _ in 0..<40 {
            let mid = (low + high) / 2
            if bezier(mid, a, c) < fraction { low = mid } else { high = mid }
        }
        return bezier((low + high) / 2, b, d)
    }
}

public typealias Easing = CubicBezierEasing

/// Material's standard easing, the default of `keptTween`.
public let FastOutSlowInEasing = CubicBezierEasing(0.4, 0.0, 0.2, 1.0)
public let LinearEasing = CubicBezierEasing(0.0, 0.0, 1.0, 1.0)

public enum Motion {
    /// Sky colour, Sprig height and hill colour (spec, Motion).
    public static let skyMs = 700

    /// Sprig's height change overshoots: `cubic-bezier(0.3, 1.5, 0.5, 1)` over 800ms.
    public static let riseMs = 800
    public static let RiseEasing: Easing = CubicBezierEasing(0.3, 1.5, 0.5, 1)

    /// True when the animator duration scale turns animations off.
    public static func isReduced(_ animatorScale: Double) -> Bool { animatorScale == 0 }

    /// The system's Reduce Motion setting, for code that has no view to read
    /// `EnvironmentValues.localReduceMotion` from.
    @MainActor public static func systemReduceMotion() -> Bool {
        #if canImport(UIKit)
        UIAccessibility.isReduceMotionEnabled
        #elseif canImport(AppKit)
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        #else
        false
        #endif
    }
}

/// A tween that turns into a snap when reduce motion is on: nil, which SwiftUI reads as "do not
/// animate". Pass the view's `@Environment(\.localReduceMotion)`.
public func keptTween(reduceMotion: Bool, durationMillis: Int = Motion.skyMs, easing: Easing = FastOutSlowInEasing) -> Animation? {
    reduceMotion ? nil : easing.animation(durationMillis: durationMillis)
}
