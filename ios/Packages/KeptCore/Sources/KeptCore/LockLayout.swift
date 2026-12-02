// Port of core/domain/LockLayout.kt.

/// What the lock screen shows (spec, Lock and Behaviour changes). Habits are ticked on the lock
/// screen itself; once the day is finished in time it turns into the open state with one
/// "Open {App}" button instead of going away on its own.
public enum LockMode: CaseIterable, Sendable {
    /// Habits left: night sky, the habits, "Phone" and "Break the lock".
    case locked

    /// Every habit done in time: gold sky, Sprig cheers, "Open {App}".
    case open

    /// Nothing left to cover (break, exception, window over, or finished late): get out of the way.
    case dismiss

    /// The mode for one emission of the lock state. A day finished in time opens the lock screen
    /// rather than dismissing it, even though the lock itself is no longer active. A day
    /// finished after the give-up time has nothing to celebrate, so it dismisses like any other
    /// lifted lock.
    ///
    /// `night` is true while night lockdown is the lock holding the phone (issue #164). It
    /// holds whether or not the day's habits are done, so a finished day does not open the
    /// screen then; it stays locked for as long as its app is. `weeklyMustDoIncomplete` is
    /// true while a weekly goal's must-do session is not logged today (issue #165).
    public static func of(
        loaded: Bool,
        lockActive: Bool,
        blockedStillLocked: Bool,
        allDoneOnTime: Bool,
        night: Bool = false,
        weeklyMustDoIncomplete: Bool = false
    ) -> LockMode {
        if !loaded { return .locked }
        if night { return lockActive && blockedStillLocked ? .locked : .dismiss }
        // A must-do session not logged (issue #165) keeps a finished day from opening the
        // screen: it stays locked while the lock holds, and gets out of the way when it lifts.
        if allDoneOnTime && !weeklyMustDoIncomplete { return .open }
        if !lockActive || !blockedStillLocked { return .dismiss }
        return .locked
    }
}

/// The lock screen's copy (spec, Lock). Final; do not reword here.
public enum LockCopy {
    /// The name used when the locked app's label is unknown (DECISIONS.md, #127).
    public static let unknownApp = "This app"

    public static func appName(_ label: String?) -> String {
        let name = label.map(KotlinText.trim) ?? ""
        return name.isEmpty ? unknownApp : name
    }

    public static func headline(app: String, open: Bool) -> String { open ? "\(app) is open." : "\(app) can wait." }

    public static let lineLocked = "Finish your promised habits to unlock."
    public static let lineOpen = "Promise kept. Enjoy it."

    public static func line(_ open: Bool) -> String { open ? lineOpen : lineLocked }

    public static func openButton(_ app: String) -> String { "Open \(app)" }

    public static let phone = "Phone"
    public static let `break` = "Break the lock"

    public static func count(done: Int, total: Int) -> String { HomeCopy.count(done: done, total: total) }

    public static func pose(_ open: Bool) -> SprigPose { open ? .cheer : .guard }

    // Night lockdown (issue #164): no app name, no habits, Sprig asleep.
    public static let nightHeadline = "It's shutdown time."

    /// "Apps open at 7:00 am."
    public static func nightLine(_ untilMinute: Int) -> String { "Apps open at \(untilMinute.minuteOfDayLabel())." }

    public static let nightPose = SprigPose.sleep
}

/// The lock notification while night lockdown holds the phone (issue #164).
public enum NightNotice {
    public static let title = "Night lockdown"

    /// "Apps open at 7:00 am"
    public static func text(_ untilMinute: Int) -> String { "Apps open at \(untilMinute.minuteOfDayLabel())" }
}

/// Where Sprig stands on the lock screen, in dp from the top of the sky (`A3-Lock`): a 280dp sky
/// whose hill's crest is at 232, the headline column at 60, Sprig 180dp on the right at 116
/// (guarding) or 80 (cheering). Like compact Home, the crest is the reference: a headline block
/// that grows with the font moves the crest down, and Sprig keeps its distance to the crest.
public enum LockSprig {
    public static let skyDp = 280
    public static let designCrestDp = skyDp - 48
    public static let textTopDp = 60

    /// The weekly variant's block starts higher, at its "Weekly goal" chip (weekly goals mockup 3).
    public static let weeklyTextTopDp = 40

    /// The weekly variant says more than the other faces (a chip, a two-clause headline, a longer
    /// line). From this font scale up Sprig steps aside and the words take the screen's width, as
    /// on the weekly goal setup screen; beside Sprig they would push the hill off a small screen.
    public static let weeklySprigMaxFontScale = 1.5
    public static func weeklyShowsSprig(_ fontScale: Double) -> Bool { fontScale < weeklySprigMaxFontScale }
    public static let sizeDp = 180

    /// Sprig's top in the design: 80 when open, 116 while guarding.
    public static func designTopDp(_ open: Bool) -> Int { open ? 80 : 116 }

    /// The crest for a headline block ending at `textBottomDp`; never above the design's.
    public static func crestDp(_ textBottomDp: Int) -> Int {
        max(designCrestDp, textBottomDp + HomeSprig.compactTextToCrestDp)
    }

    /// Sprig's top for a crest at `crestDp`. A Sprig drawn smaller than `sizeDp` (a narrow screen)
    /// keeps the design's bottom edge, so its lower body stays behind the hill.
    public static func topDp(crestDp: Int, open: Bool, sprigDp: Int = sizeDp) -> Int {
        crestDp - (designCrestDp - designTopDp(open)) + (sizeDp - sprigDp)
    }
}
