// Port of core/ui/SkyRamp.kt.

import SwiftUI

/// Which sky a screen shows for its progress, and whether text and status bar icons on it are
/// light. Pure, so the rules are unit tested (`SkyRampTests`).
public enum SkyRamp {
    /// `round(done / total × steps)`, rounding half up like the design's `Math.round`.
    public static func index(done: Int, total: Int, steps: Int) -> Int {
        if total <= 0 { return 0 }
        let d = min(max(done, 0), total)
        // floor(steps × d / total + 1/2), in integers so 1/4 × 6 = 1.5 rounds to 2 exactly.
        return (2 * steps * d + total) / (2 * total)
    }

    /// Home: one of the seven `Sky.progressRamp` colours.
    public static func homeIndex(done: Int, total: Int) -> Int { index(done: done, total: total, steps: Sky.progressRamp.count - 1) }

    public static func homeSky(done: Int, total: Int) -> Color { Sky.progressRamp[homeIndex(done: done, total: total)] }

    /// Text on the Home sky is light while the index is below the halfway point of the ramp
    /// (index 0 to 2 of 0 to 6), else ink.
    public static func homeTextIsLight(done: Int, total: Int) -> Bool { homeIndex(done: done, total: total) < homeHalfway }

    /// Lock while locked: one of the five `Sky.lockRamp` colours.
    public static func lockIndex(done: Int, total: Int) -> Int { index(done: done, total: total, steps: Sky.lockRamp.count - 1) }

    /// Lock: the ramp while anything is left, gold when everything is done.
    public static func lockSky(done: Int, total: Int) -> Color {
        total > 0 && done >= total ? Sky.gold : Sky.lockRamp[lockIndex(done: done, total: total)]
    }

    /// Every lock-ramp colour is a night colour, so text stays light until the gold sky.
    public static func lockTextIsLight(done: Int, total: Int) -> Bool { !(total > 0 && done >= total) }

    /// The text colour for a sky whose content is light or dark.
    public static func textOn(_ lightContent: Bool) -> Color { lightContent ? DaybreakColors.skyTextLight : DaybreakColors.ink }

    /// For a fixed sky (night, gold, tide…): light content when the colour is dark. The cut sits
    /// between the ramp's index 2 (`#6E5590`, light text) and index 3 (`#B57F98`, ink), so it
    /// agrees with `homeTextIsLight` at every step.
    public static func prefersLightContent(_ sky: Color) -> Bool { luminance(sky) < luminanceCut }

    /// The colour's relative luminance, 0 (black) to 1 (white), as Android's `Color.luminance()`.
    static func luminance(_ color: Color) -> Double {
        let c = color.resolve(in: EnvironmentValues())
        func clamped(_ v: Float) -> Double { min(max(Double(v), 0), 1) }
        return 0.2126 * clamped(c.linearRed) + 0.7152 * clamped(c.linearGreen) + 0.0722 * clamped(c.linearBlue)
    }

    private static let homeHalfway = 3
    private static let luminanceCut = 0.2
}
