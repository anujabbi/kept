import SwiftUI

// Port of the Android app's `core/ui/Tokens.kt`. Screens use these names; a hex that has a token is
// never written anywhere else. The app is light only, so these are plain constants.

extension Color {
    /// A colour from a 0xRRGGBB literal.
    public init(rgb: UInt32) {
        self.init(.sRGB, red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255)
    }

    /// A colour from a 0xAARRGGBB literal, as the Android tokens are written.
    public init(argb: UInt32) {
        self.init(
            .sRGB,
            red: Double((argb >> 16) & 0xFF) / 255, green: Double((argb >> 8) & 0xFF) / 255, blue: Double(argb & 0xFF) / 255,
            opacity: Double((argb >> 24) & 0xFF) / 255
        )
    }
}
/// Daybreak colour tokens, ported from the spec's "Design tokens" tables and the design source
/// (`docs/design/daybreak/`). Screens use these names; a hex that has a token is never written
/// anywhere else. The app is light only, so these are plain constants, not a theme switch.
public enum DaybreakColors {
    public static let ink = Color(argb: 0xFF1E_1B3C)
    public static let inkSoft = Color(argb: 0xFF3A_3658)
    public static let muted = Color(argb: 0xFF5C_5878)
    public static let faint = Color(argb: 0xFF8D_88A8)
    public static let cream = Color(argb: 0xFFFF_F9F1)
    public static let white = Color(argb: 0xFFFF_FFFF)
    public static let line = Color(argb: 0xFFEF_E4D6)
    public static let lineSoft = Color(argb: 0xFFF1_E8DC)
    public static let field = Color(argb: 0xFFE6_DCCE)
    public static let rowLine = Color(argb: 0xFFEA_DFD2)
    public static let purple = Color(argb: 0xFF5B_4BD6)
    public static let purpleTint = Color(argb: 0xFFEC_E9FF)
    public static let purplePale = Color(argb: 0xFFF3_EFFF)
    public static let purpleTrack = Color(argb: 0xFFDC_D6FA)
    public static let purpleDone = Color(argb: 0xFFB9_B0F7)
    public static let ring = Color(argb: 0xFFCF_C8E6)
    public static let disabled = Color(argb: 0xFFB9_B4CC)
    public static let streakGold = Color(argb: 0xFFFF_B81F)
    public static let shieldBlue = Color(argb: 0xFF2F_6FC4)
    public static let shieldTint = Color(argb: 0xFFD9_E6FA)
    public static let danger = Color(argb: 0xFFA3_2D2D)
    public static let dangerTint = Color(argb: 0xFFFB_E3E3)
    public static let amber = Color(argb: 0xFFB2_6A00)
    public static let amberTint = Color(argb: 0xFFFF_F0D6)
    public static let green = Color(argb: 0xFF1F_7A45)
    public static let greenBright = Color(argb: 0xFF2F_A866)
    public static let greenTint = Color(argb: 0xFFE6_F5EC)

    // Values the design source uses that the spec's table does not name. They get tokens too,
    // so no screen has to hard-code them.
    /// Placeholder in Add a habit's name field (`A9-Habit-edit`).
    public static let placeholder = Color(argb: 0xFF9A_95B3)
    /// Text on a selectable purple-tint chip (`A9-Habit-edit`).
    public static let purpleInk = Color(argb: 0xFF3A_2FA0)
    /// Body text of the "Lock is off" banner (`A18-Parts`).
    public static let dangerInk = Color(argb: 0xFF6E_1C1C)
    /// Body text of the first-landing banner (`A18-Parts`).
    public static let greenText = Color(argb: 0xFF1F_4D33)
    /// Title and button text of the first-landing banner (`A18-Parts`).
    public static let greenInk = Color(argb: 0xFF14_532D)
    /// Body text of the "Too late" banner (`A18-Parts`).
    public static let amberInk = Color(argb: 0xFF5C_3A00)
    /// "Too late" label on a habit row done late (`A18-Parts`).
    public static let amberLabel = Color(argb: 0xFF8A_4B00)
    /// Ground of a habit row done late (`A18-Parts`).
    public static let lateRow = Color(argb: 0xFFF6_F2EC)
    /// A missed day in Home's week row (spec, Home).
    public static let missedDay = Color(argb: 0xFFE6_E2EE)
    /// Text on a sky in the dark half of its ramp.
    public static let skyTextLight = Color(argb: 0xFFFF_F4E4)
    /// "Unlock anyway (42s)" while the break countdown runs (`A4-Break`).
    public static let waitingInk = Color(argb: 0xFF6E_6A88)
    /// The break screen's speech bubble shadow, `rgba(30,27,60,0.12)` (`A4-Break`).
    public static let bubbleShadow = Color(argb: 0x1F1E_1B3C)
    /// The line under the form name on the Tide sky (`A6-Collection`).
    public static let tideInk = Color(argb: 0xFF2A_3A5C)
    /// Text of the "{Next} in {n} days" pill on the Tide sky (`A6-Collection`).
    public static let tidePill = Color(argb: 0xFF1F_4F8A)
    /// "Always open" chips and the "On" permission tag (`A12-Exceptions`, `A13-Permissions`).
    public static let openTint = Color(argb: 0xFFEA_F5EE)
    /// Text of those chips and tags, and "Stays open" under an excepted app.
    public static let openInk = Color(argb: 0xFF1F_6B3F)
    /// Border of a permission card that is required and not granted (`A13-Permissions`).
    public static let requiredRing = Color(argb: 0xFFF5_D9A8)
    /// The shield rule's icon tile (`A14-Onb-Ready`).
    public static let shieldTile = Color(argb: 0xFFE3_EEFB)
    /// "Shield used" on a history row (`A15-History`); the same blue as the Tide pill.
    public static let shieldInk = tidePill
    /// A day done too late in History: the dot's fill and ring (`A15-History`).
    public static let lateTint = Color(argb: 0xFFFB_E6CC)
    public static let lateRing = Color(argb: 0xFFD9_A441)
    /// A day still to come in a weekly goal's strip (weekly goals mockup 4).
    public static let weekRing = Color(argb: 0xFFE0_D6C8)
}

/// The top band of each screen. See `SkyRamp` for which one a screen shows.
public enum Sky {
    public static let night = Color(argb: 0xFF2B_2760)
    public static let gold = Color(argb: 0xFFFF_C23D)
    public static let dawn = Color(argb: 0xFFFF_D0A6)
    public static let overcast = Color(argb: 0xFFCF_CBDD)
    public static let tide = Color(argb: 0xFFBF_D9F2)
    public static let lilac = Color(argb: 0xFFEC_E9FF)
    /// Lock screen hill and ground while locked.
    public static let lockGround = Color(argb: 0xFF1B_1842)
    /// Recap when the lock was off (`A5-Recap-lockoff`).
    public static let recapLockOff = Color(argb: 0xFFDC_D6EA)
    /// Recap when everything was ticked too late (`A5-Recap-late`).
    public static let recapTooLate = Color(argb: 0xFFE9_C3B0)

    /// Home: index `round(done / total × 6)`.
    public static let progressRamp: [Color] = [
        night, Color(argb: 0xFF3E_3478), Color(argb: 0xFF6E_5590), Color(argb: 0xFFB5_7F98), Color(argb: 0xFFE9_A99A), dawn, gold,
    ]

    /// Lock while locked: index `round(done / total × 4)`; gold once everything is done.
    public static let lockRamp: [Color] = [
        night, Color(argb: 0xFF33_2D6C), Color(argb: 0xFF3E_3478), Color(argb: 0xFF4A_3E86), Color(argb: 0xFF5A_4A9A),
    ]
}

/// The lock screen while locked (`A3-Lock`): text, the footer rule and the dark habit rows on the
/// `Sky.lockGround`. Once everything is done the screen uses the cream page colours instead.
public enum LockPalette {
    /// Secondary text on the lock sky and ground.
    public static let soft = Color(argb: 0xFFD8_D3F5)
    /// The footer's top rule.
    public static let rule = Color(argb: 0xFF2E_2A5E)
    /// A to-do row's border and its empty ring.
    public static let rowLine = Color(argb: 0xFF4A_4590)
    public static let ring = Color(argb: 0xFFA9_A3DC)
    /// A done row: fill and border; its dot is `Sky.gold` with an ink check.
    public static let rowDone = Color(argb: 0xFF3E_3895)
    public static let rowDoneLine = Color(argb: 0xFF8B_7CF6)
    /// The weekly variant (weekly goals mockup 3): the "Weekly goal" chip's ground, white at 12%.
    public static let chip = Color(argb: 0x1FFF_FFFF)
    /// The dash in a skipped day of the weekly strip.
    public static let dash = Color(argb: 0xFF7D_77B8)
}
