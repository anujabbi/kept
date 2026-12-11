// Port of core/domain/SettingsLayout.kt. `SettingsRowFit` is in its own file.

/// Settings copy (spec, Settings; `A7-Settings`, `A15-History`). Final; do not reword here.
public enum SettingsCopy {
    public static let nbsp: Character = "\u{00A0}"

    public static let title = "Settings"

    public static let groupPromise = "Your promise"
    public static let lockFrom = "Lock apps from"
    public static let giveUp = "Give-up time"
    public static let giveUpHint = "After this, apps open and the day is missed"

    /// The confirm when Set in "Lock apps from" would open apps early during a lock (issue #154).
    public static let lockFromWhileLocked = "Your apps are locked right now. Changing when the lock starts opens them early. Still change it?"
    /// The confirm when Set in "Give-up time" would open apps early during a lock (issue #1).
    public static let giveUpWhileLocked = "Your apps are locked right now. Changing the give-up time opens them early. Still change it?"

    public static let groupLock = "Lock"
    public static let exceptions = "Exceptions"
    public static let exceptionsHint = "Apps that never lock"
    public static let breakLength = "Unlock length after a break"
    public static let permissions = "Permissions"
    public static let allSet = "All set"

    // Night lockdown (issue #164)
    public static let groupNight = "Night lockdown"
    public static let night = "Night lockdown"
    public static let nightHint = "Apps lock at night so you stop scrolling"
    public static let nightStart = "Starts at"
    public static let nightEnd = "Ends at"
    public static let nightCustom = "Custom…"
    public static let midnight = "Midnight"
    public static let nightWindowError = "Pick an end time 1 to 12 hours after the start."

    /// The confirms when a change would open apps that night lockdown is holding right now.
    public static let nightOffWhileLocked = "Your apps are locked right now. Turning off night lockdown opens them. Still turn it off?"
    public static let nightStartWhileLocked = "Your apps are locked right now. Starting night lockdown later opens them early. Still change it?"
    public static let nightEndWhileLocked = "Your apps are locked right now. Ending night lockdown earlier opens them sooner. Still change it?"

    /// A night lockdown time: "Midnight" for minute 0, else like `time`.
    public static func nightTime(_ minute: Int) -> String { minute == 0 ? midnight : time(minute) }

    public static let groupReminders = "Reminders and privacy"
    public static let reminders = "Reminders"
    public static let remindersHint = "Three nudges a day"
    public static let analytics = "Send anonymous usage data"
    public static let analyticsHint = "No name, no email, never which apps you use."

    public static let history = "History"

    /// Its own card under History; opens KEPT's App Store listing (#270).
    public static let rate = "Rate KEPT"
    public static let rateHint = "Tell others if KEPT helps"
    public static let privacy = "KEPT never shares your app usage, screen time, or location with anyone."

    /// What a switch says to VoiceOver.
    public static let on = "On"
    public static let off = "Off"

    /// The break lengths the editor offers, in minutes.
    public static let breakLengths = [15, 30, 60]

    /// "7:00 am", with a no-break space so the time never wraps.
    public static func time(_ minute: Int) -> String { KotlinText.noBreak(minute.minuteOfDayLabel()) }

    /// Exceptions row value: "2 apps", "1 app", "0 apps".
    public static func exceptions(_ n: Int) -> String { n == 1 ? "1\(nbsp)app" : "\(n)\(nbsp)apps" }

    /// Break length value and editor choice: "30 min".
    public static func minutes(_ m: Int) -> String { "\(m)\(nbsp)min" }

    /// Permissions row value: "All set" when nothing on the page is off, else "{n} off".
    public static func permissions(_ off: Int) -> String { off <= 0 ? allSet : "\(off)\(nbsp)off" }

    /// History row value: "Best streak 12".
    public static func bestStreak(_ n: Int) -> String { "Best\(nbsp)streak\(nbsp)\(n)" }

    // History (A15)
    public static let historyEmpty = "Your first recap lands after tonight."
    public static let historyDays = 14

    /// "Your last 14 days. Best streak: 12 days."
    public static func historyLine(_ best: Int) -> String {
        "Your last \(historyDays) days. Best streak: \(best) \(best == 1 ? "day" : "days")."
    }

    /// "2 of 2", joined by no-break spaces.
    public static func habitsDone(done: Int, total: Int) -> String { "\(done)\(nbsp)of\(nbsp)\(total)" }

    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// "Mon" to "Sun": the first three letters of the day's English name.
    private static func shortDay(_ day: DayOfWeek) -> String {
        String(day.name.prefix(1)) + day.name.dropFirst().prefix(2).lowercased()
    }

    /// "Tue 29 Sep", joined by no-break spaces.
    public static func date(_ d: LocalDate) -> String {
        let month = months.indices.contains(d.month - 1) ? months[d.month - 1] : ""
        return "\(shortDay(d.dayOfWeek))\(nbsp)\(d.day)\(nbsp)\(month)"
    }

    /// A history row's outcome label (spec, Settings). Slipped reads "Missed" here.
    public static func outcome(_ o: RecapOutcome) -> String {
        switch o {
        case .kept: "Kept"
        case .shield: "Shield\(nbsp)used"
        case .slipped: "Missed"
        case .tooLate: "Too\(nbsp)late"
        case .lockOff: "Lock\(nbsp)was\(nbsp)off"
        case .writtenOff: "Written\(nbsp)off"
        }
    }
}

/// Which lock window editor Set was tapped in.
public enum LockWindowField: CaseIterable, Sendable {
    case lockFrom, giveUp
}

/// What Set in a lock window editor changes (issue #154): the new window and the confirm that
/// editor shows during a lock. `of` is nil when the picked time is the one already saved, so
/// an unchanged Set saves nothing and asks nothing.
public struct LockWindowEdit: Equatable, Sendable {
    public var from: Int
    public var due: Int
    public var confirm: String

    public init(from: Int, due: Int, confirm: String) {
        self.from = from
        self.due = due
        self.confirm = confirm
    }

    public static func of(field: LockWindowField, picked: Int, from: Int, due: Int) -> LockWindowEdit? {
        switch field {
        case .lockFrom:
            picked == from ? nil : LockWindowEdit(from: picked, due: due, confirm: SettingsCopy.lockFromWhileLocked)
        case .giveUp:
            picked == due ? nil : LockWindowEdit(from: from, due: picked, confirm: SettingsCopy.giveUpWhileLocked)
        }
    }
}

/// The Settings sky (`A7-Settings`): a lilac band 190dp tall with "Settings" (40/800) at
/// `left 24, top 64` and a 130dp Sprig at `left 246, top 34`, that is 14dp in from the right
/// edge of the 390dp frame. The hill's crest is 48dp above the band's bottom edge (142).
///
/// Widths come from the real screen: the title gets what is left beside Sprig, and a taller
/// title (large font) moves the crest, and Sprig with it, down.
public enum SettingsSky {
    public static let textSideDp = 24
    public static let textTopDp = 64
    public static let sprigDp = 130
    public static let sprigEndDp = 14
    /// Space kept between the title and Sprig's box.
    public static let gapDp = 8
    public static let designCrestDp = 142
    /// Sprig's bottom sits this far below the crest in the design (164 − 142).
    public static let sprigBelowCrestDp = 22
    /// Space kept between the bottom of the title and the crest.
    public static let textToCrestDp = 12

    /// The title's width on a screen `screenDp` wide.
    public static func titleWidthDp(_ screenDp: Int) -> Int { screenDp - textSideDp - sprigEndDp - sprigDp - gapDp }

    /// The crest for a title ending at `textBottomDp`; never above the design's.
    public static func crestDp(_ textBottomDp: Int) -> Int { max(designCrestDp, textBottomDp + textToCrestDp) }

    /// Sprig's top for a crest at `crestDp` on a screen `screenDp` wide: its bottom keeps the
    /// design's 22dp under the crest, and goes at least `HillEdge.underDp` under the hill at both
    /// lower corners, so the hill always hides its lower body.
    public static func sprigTopDp(crestDp: Int, screenDp: Int) -> Int {
        // Single precision, as Android computes it, so the hill rounds up to the same whole dp.
        let right = Float(screenDp - sprigEndDp)
        let left = right - Float(sprigDp)
        let under: Float = HillEdge.bottomUnder(crestDp: Float(crestDp), screenDp: Float(screenDp), left: left, right: right)
        let bottom = max(crestDp + sprigBelowCrestDp, Int(under.rounded(.up)))
        return bottom - sprigDp
    }
}
