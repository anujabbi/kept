import Foundation
import KeptCore
import KeptData

/// Which pre-drawn Sprig the shield shows. The files are written by the app (`ShieldIconWriter`,
/// KeptLockUI) into `ShieldSurface`; the shield extension bundles a copy of each to fall back on.
public enum ShieldIcon: String, Codable, CaseIterable, Sendable {
    /// Sprig on guard, as on the Android lock screen while locked (`LockCopy.pose`).
    case `guard`
    /// Sprig asleep, as on the night lockdown screen (`LockCopy.nightPose`).
    case sleep

    public var pose: SprigPose {
        switch self {
        case .guard: LockCopy.pose(false)
        case .sleep: LockCopy.nightPose
        }
    }

    /// The file's name, in `ShieldSurface.directory` and in the shield extension's bundle.
    public var fileName: String { "shield-sprig-\(rawValue).png" }
}

/// The size the shield's Sprig is drawn at, shared by the app, which draws it, and the shield
/// configuration extension, which loads it.
public enum ShieldIconSpec {
    /// The image is square, this many points across.
    public static let points = 96.0
    /// Pixels to the point: an iPhone's 3.
    public static let scale = 3.0
}

/// What Apple's shield says over a locked app: the few strings the shield configuration
/// extension needs. `LockEnforcer.refresh()` writes it into the App Group, so the extension reads
/// one small file and neither opens the database nor runs a rule.
///
/// The copy is Android's lock screen copy (`LockCopy`, `WeeklyLockCopy`), unchanged.
public struct ShieldFace: Codable, Equatable, Sendable {
    /// The title when it does not name the locked app. Nil on the habits face, whose title is
    /// "{App} can wait." and so is finished by the extension, which is told the app (`title`).
    public var headline: String?
    /// The line under the title.
    public var line: String
    public var icon: ShieldIcon

    public init(headline: String?, line: String, icon: ShieldIcon) {
        self.headline = headline
        self.line = line
        self.icon = icon
    }

    /// The habits face, and what the shield says when nothing has been written yet.
    public static let habits = ShieldFace(headline: nil, line: LockCopy.lineLocked, icon: .guard)

    /// The title over `app`: the locked app's name as Apple gives it, a site's domain, or nil
    /// when Apple gives neither ("This app can wait.").
    public func title(app: String?) -> String {
        headline ?? LockCopy.headline(app: LockCopy.appName(app), open: false)
    }

    /// The face for `kind`, as the Android lock screen words it.
    ///
    /// - night: "It's shutdown time." / "Apps open at 7:00 am."
    /// - weekly: the weekly lock screen's headline and line for the first goal still holding,
    ///   "4 days left, 4 to go." / "No exercise yet this week. Do today's session to unlock."
    /// - habits: "{App} can wait." / "Finish your promised habits to unlock."
    public static func of(kind: LockScreenKind, state: LockState) -> ShieldFace {
        switch kind {
        case .night:
            return ShieldFace(headline: LockCopy.nightHeadline, line: LockCopy.nightLine(state.settings.nightUntilMinute), icon: .sleep)
        case .weekly:
            guard let holding = state.weeklyMustDo.first else { return .habits }
            let screen = WeeklyLockScreen.of(activity: holding.goal.title, week: holding.week, daysPerWeek: holding.goal.daysPerWeek)
            return ShieldFace(headline: screen.headline, line: screen.line, icon: .guard)
        case .habits:
            return .habits
        }
    }
}

/// The shield's colours as `0xAARRGGBB`, for the shield configuration extension, which cannot
/// link KeptUI. Each is a KeptUI token; `ShieldPaletteTests` (KeptLockUITests) holds them to it.
public enum ShieldPalette {
    /// `Sky.night`: the lock screen's sky while locked.
    public static let background: UInt32 = 0xFF2B_2760
    /// `DaybreakColors.skyTextLight`: the headline on a dark sky.
    public static let title: UInt32 = 0xFFFF_F4E4
    /// `LockPalette.soft`: the line under it.
    public static let subtitle: UInt32 = 0xFFD8_D3F5
    /// The primary button is the light text colour with ink on it, as the lock screen's outlined
    /// "Phone" button reads on the same sky.
    public static let primaryButton: UInt32 = title
    /// `DaybreakColors.ink`.
    public static let primaryButtonLabel: UInt32 = 0xFF1E_1B3C
    /// `LockPalette.soft`, as "Break the lock" is drawn.
    public static let secondaryButtonLabel: UInt32 = subtitle
}
