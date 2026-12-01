// Port of core/domain/OnboardingLayout.kt.

/// Onboarding step 3, "When does the lock run?" (`A11-Onb-Rule`): the lock window on a 6 am to
/// midnight bar, moved with − / + in 30 minute steps. The rules are the design script's, in
/// minutes of the day: the start never goes before 6:00 am, give-up never after 11:30 pm, and
/// give-up stays at least two hours after the start.
///
/// The values start from the stored lock window (the Settings defaults on a fresh install). A
/// stored window outside the bar (one that runs past midnight, set in Settings) is brought inside
/// it by `normalize` when shown; the step only writes it back if the person moves it.
public enum LockWindowRules {
    public static let stepMin = 30
    public static let minGapMin = 120
    /// The bar's left end, and the earliest start: 6:00 am.
    public static let barStartMin = 6 * 60
    /// The bar's right end: midnight.
    public static let barEndMin = 24 * 60
    /// The latest give-up time: 11:30 pm.
    public static let latestDueMin = barEndMin - stepMin
    /// The latest start, so that give-up still fits two hours later: 9:30 pm.
    public static let latestFromMin = latestDueMin - minGapMin

    public struct Window: Equatable, Sendable {
        public var fromMinute: Int
        public var dueMinute: Int

        public init(fromMinute: Int, dueMinute: Int) {
            self.fromMinute = fromMinute
            self.dueMinute = dueMinute
        }
    }

    public static func normalize(fromMinute: Int, dueMinute: Int) -> Window {
        let from = min(max(fromMinute, barStartMin), latestFromMin)
        let due = min(max(dueMinute, from + minGapMin), latestDueMin)
        return Window(fromMinute: from, dueMinute: due)
    }

    public static func fromEarlier(_ w: Window) -> Window {
        Window(fromMinute: max(barStartMin, w.fromMinute - stepMin), dueMinute: w.dueMinute)
    }

    public static func fromLater(_ w: Window) -> Window {
        Window(fromMinute: min(w.dueMinute - minGapMin, w.fromMinute + stepMin), dueMinute: w.dueMinute)
    }

    public static func dueEarlier(_ w: Window) -> Window {
        Window(fromMinute: w.fromMinute, dueMinute: max(w.fromMinute + minGapMin, w.dueMinute - stepMin))
    }

    public static func dueLater(_ w: Window) -> Window {
        Window(fromMinute: w.fromMinute, dueMinute: min(latestDueMin, w.dueMinute + stepMin))
    }

    public static func canFromEarlier(_ w: Window) -> Bool { fromEarlier(w) != w }
    public static func canFromLater(_ w: Window) -> Bool { fromLater(w) != w }
    public static func canDueEarlier(_ w: Window) -> Bool { dueEarlier(w) != w }
    public static func canDueLater(_ w: Window) -> Bool { dueLater(w) != w }

    /// Where `minute` falls on the bar, 0 at 6 am and 1 at midnight.
    public static func barFraction(_ minute: Int) -> Double {
        min(max(Double(minute - barStartMin) / Double(barEndMin - barStartMin), 0), 1)
    }
}

/// Onboarding copy (spec, Welcome and Onboarding; `A1`, `A10`–`A14`). Final; do not reword here.
public enum OnboardingCopy {
    public static let steps = 7
    private static let nbsp: Character = "\u{00A0}"

    // Welcome (A1)
    public static let brand = "KEPT"
    public static let welcomeHeadline = "Habits first. Phone after."
    public static let welcomeLine = "Your apps stay locked until today's habits are done."
    public static let welcomeButton = "Pick my habits"
    public static let welcomeCaption = "This is Sprig. It grows every day you keep your promise."

    // Habits (A10)
    public static let habitsTitle = "What habits will you keep?"
    public static let habitsLine = "Pick two or three. You can change them later."
    public static let addYourOwn = "Add your own"

    // How often (#205): the chip on a ticked row, which opens the habit's promise (#218).
    public static let everyDay = "Every day"
    public static let changeHowOften = "Change how often"
    public static let needsDaily = "Set one habit to every day to continue."

    /// A chip: "Every day", or "4 days a week" (`WeeklyGoalCopy.days`) for `days` a week.
    public static func cadence(_ days: Int?) -> String {
        guard let days else { return everyDay }
        return WeeklyGoalCopy.days(days)
    }

    /// What VoiceOver reads on a chip: "Exercise, 4 days a week. Change how often".
    public static func cadenceDescription(title: String, days: Int?) -> String {
        "\(title), \(days.map(WeeklyGoalCopy.days) ?? "every day"). \(changeHowOften)"
    }

    /// Under Continue: "2 daily habits", "1 daily habit · 1 weekly goal"; "Pick at least one" with
    /// nothing ticked, and `needsDaily` when every ticked habit is weekly.
    public static func habitsFooter(daily: Int, weekly: Int) -> String {
        if daily == 0 && weekly == 0 { return "Pick at least one" }
        if daily == 0 { return needsDaily }
        if weekly == 0 { return dailyCount(daily) }
        return "\(dailyCount(daily)) · \(weekly) weekly \(weekly == 1 ? "goal" : "goals")"
    }

    private static func dailyCount(_ n: Int) -> String { "\(n) daily \(n == 1 ? "habit" : "habits")" }

    /// A habit row's second line: "30 min", "10 pages", "Photo check-in", "Tap when done".
    public static func habitDetail(proof: ProofType, target: Int, unit: String) -> String {
        if proof == .photo { return "Photo check-in" }
        if target <= 1 { return "Tap when done" }
        return "\(target) \(unit)"
    }

    // Shutdown time (#164, #218): after the lock window, with Sprig's note and two sliders.
    public static let shutdownTitle = "Pick a shutdown time"
    public static let shutdownLine = "Sprig highly recommends a shutdown time, so your phone doesn't eat into your sleep."
    public static let skip = "Skip"

    // Lock window (A11)
    public static let ruleTitle = "When does the lock run?"
    public static let ruleLine = "Pick the window. Apps lock at the start and open once your habits are done."
    public static let lockFrom = "Lock apps from"
    public static let lockFromHint = "Most people pick when they wake up"
    public static let giveUp = "Give up at"
    public static let giveUpHint = "After this, the day is missed"
    public static let barLabels = ["6\(nbsp)am", "noon", "6\(nbsp)pm", "midnight"]

    /// "7:00 am", with a no-break space so the time never wraps.
    public static func time(_ minute: Int) -> String { KotlinText.noBreak(minute.minuteOfDayLabel()) }

    /// The sentence under the bar, split around the two bold times.
    public static func ruleSentence(fromMinute: Int, dueMinute: Int) -> [(String, Bool)] {
        [
            ("From ", false),
            (time(fromMinute), true),
            (", everything but the essentials locks until your habits are done. If they are not done by ", false),
            (time(dueMinute), true),
            (", apps open and the day is missed.", false),
        ]
    }

    // What stays open (A12)
    public static let exceptionsTitle = "What stays open?"
    public static let exceptionsLine = "Phone, messages, maps and camera always work. Add only apps you truly need: every exception is a gap in the lock."
    public static let alwaysOpen = "Always open"
    public static let yourExceptions = "Your exceptions"
    public static let searchApps = "Search apps"
    public static let staysOpen = "Stays open"
    public static let locks = "Locks"
    /// What the chips show before the device's own always-open apps have loaded.
    public static let alwaysOpenDefault = ["Phone", "Messages", "Maps", "Camera", "Settings", "Clock"]

    public static func appsOpen(_ n: Int) -> String {
        switch n {
        case 0: "Everything locks"
        case 1: "1 app stays open"
        default: "\(n) apps stay open"
        }
    }

    // Permissions (A13)
    public static let permissionsTitle = "Let KEPT do its job"
    public static let permissionsLine = "The lock needs to see which app is in front and step in front of it. It never reads what is inside your apps."
    public static let permissionsHollow = "If usage access goes off during a lock window, that day shows as hollow: it does not count, and it does not break your streak."
    public static let grant = "Grant"

    // How Sprig works (A14)
    public static let readyTitle = "How Sprig works"
    public static let ruleGrowsBold = "Every day you keep your promise, Sprig grows."
    public static let ruleGrows = " At streak milestones it changes form and gets a new outfit."
    public static let ruleBreaksBold = "Breaking the lock always works."
    public static let ruleBreaks = " It takes a 60-second wait and costs Sprig a level. After three breaks in a week, the day is written off."
    public static let ruleShieldBold = "One shield a week"
    public static let ruleShield = " forgives a missed day. Everything else is on you."
    /// Only when a weekly goal was chosen (#205).
    public static let ruleWeeklyBold = "Weekly goals lock only when you'd fall behind."
    public static let ruleWeekly = " On other days you can skip them."
    public static let startToday = "Start today"
    public static let starting = "Starting…"

    public static let `continue` = "Continue"

    public static func stepOf(_ step: Int) -> String { "Step \(step) of \(steps)" }
}

/// The hill's top edge (spec, The hill): the ellipse `(-60, crest, width + 60, crest + 96)` in dp,
/// on a screen `screenDp` wide, at `x`.
public enum HillEdge {
    public static let overhangDp = 60.0
    public static let radiusDp = 48.0

    public static func topDp(crestDp: Double, screenDp: Double, x: Double) -> Double {
        top(crestDp: crestDp, screenDp: screenDp, x: x)
    }

    /// How far below the hill's edge a Sprig box's bottom corners sit, at least.
    public static let underDp = 2.0

    /// The lowest of the hill's edge at a box from `left` to `right`, plus `underDp`: a Sprig box
    /// whose bottom is at least here has its lower body behind the hill at both corners.
    public static func bottomUnderDp(crestDp: Double, screenDp: Double, left: Double, right: Double) -> Double {
        bottomUnder(crestDp: crestDp, screenDp: screenDp, left: left, right: right)
    }

    // The same arithmetic in either floating-point width. The layouts that round the edge to a
    // whole dp work in `Float`, as Android does, so an edge that lands on a whole number rounds
    // the same way on both platforms.

    static func top<F: BinaryFloatingPoint>(crestDp: F, screenDp: F, x: F) -> F {
        let a = screenDp / 2 + F(overhangDp)
        let k = min(max((x - screenDp / 2) / a, -1), 1)
        return crestDp + F(radiusDp) - F(radiusDp) * (1 - k * k).squareRoot()
    }

    static func bottomUnder<F: BinaryFloatingPoint>(crestDp: F, screenDp: F, left: F, right: F) -> F {
        max(top(crestDp: crestDp, screenDp: screenDp, x: left), top(crestDp: crestDp, screenDp: screenDp, x: right)) + F(underDp)
    }
}

/// The welcome screen's layout (`A1-Welcome`, 390 × 844): the text block from 72dp, Sprig 350dp
/// centred with its bottom 10dp under the hill's crest, and the button block 36dp from the bottom
/// with the crest 58dp above it. Every value is in dp from the top of the window, below the
/// status bar.
///
/// Measured from the real screen: the crest sits above the button block; Sprig is as big as fits
/// between the text block and the crest (at most 350dp, and 20dp in from each side), with its
/// bottom also under the hill at both lower corners. When even `sprigMinDp` does not fit (small
/// screen, large font), the page grows taller than the screen and scrolls.
public enum WelcomeLayout {
    public static let textTopDp = 72
    public static let textSideDp = 28
    public static let sprigDp = 350
    public static let sprigSideDp = 20
    public static let sprigMinDp = 120
    /// Sprig's bottom sits this far below the crest (`top: 300` + 350 against the hill at 640).
    public static let sprigBelowCrestDp = 10
    /// The crest sits this far above the button block (`A1`: 640 against about 698).
    public static let crestAboveButtonsDp = 58
    public static let bottomDp = 36
    /// Space kept between the text block and Sprig's box.
    public static let textGapDp = 12

    public struct Spec: Equatable, Sendable {
        public var pageDp: Double
        public var crestDp: Double
        public var sprigDp: Double
        public var sprigTopDp: Double
        public var sprigLeftDp: Double

        public init(pageDp: Double, crestDp: Double, sprigDp: Double, sprigTopDp: Double, sprigLeftDp: Double) {
            self.pageDp = pageDp
            self.crestDp = crestDp
            self.sprigDp = sprigDp
            self.sprigTopDp = sprigTopDp
            self.sprigLeftDp = sprigLeftDp
        }
    }

    /// For a screen `screenW` × `screenH` dp (below the status bar, above the home indicator),
    /// a text block ending at `textBottomDp` and a button block `buttonsDp` tall.
    ///
    /// Worked out in single precision, as Android does, because Sprig's size is cut to a whole dp
    /// on the way; the result is the same numbers, widened.
    public static func spec(screenW: Double, screenH: Double, textBottomDp: Double, buttonsDp: Double) -> Spec {
        let screenW = Float(screenW), screenH = Float(screenH)
        let textBottomDp = Float(textBottomDp), buttonsDp = Float(buttonsDp)
        let maxSprig = min(Float(sprigDp), screenW - Float(2 * sprigSideDp))

        func placed(page: Float, crest: Float, size: Float, bottom: Float, left: Float) -> Spec {
            Spec(pageDp: Double(page), crestDp: Double(crest), sprigDp: Double(size), sprigTopDp: Double(bottom - size), sprigLeftDp: Double(left))
        }

        func fit(_ page: Float) -> Spec {
            let crest = page - Float(bottomDp) - buttonsDp - Float(crestAboveButtonsDp)
            var size = maxSprig
            // The bottom also has to clear the hill's curve at the box's corners, which a wider
            // box reaches further down; shrink until the box fits above the text gap.
            for _ in 0..<40 {
                let left = (screenW - size) / 2
                let bottom = max(crest + Float(sprigBelowCrestDp), HillEdge.bottomUnder(crestDp: crest, screenDp: screenW, left: left, right: left + size))
                let room = bottom - textBottomDp - Float(textGapDp)
                if room >= size { return placed(page: page, crest: crest, size: size, bottom: bottom, left: left) }
                size = max(room.rounded(.down), 0)
            }
            let left = (screenW - size) / 2
            let bottom = max(crest + Float(sprigBelowCrestDp), HillEdge.bottomUnder(crestDp: crest, screenDp: screenW, left: left, right: left + size))
            return placed(page: page, crest: crest, size: size, bottom: bottom, left: left)
        }

        let onScreen = fit(screenH)
        if onScreen.sprigDp >= Double(sprigMinDp) { return onScreen }
        // Grow the page until a Sprig of sprigMinDp fits; the page then scrolls.
        var page = screenH
        while page < screenH + 2000 {
            page += 8
            var s = fit(page)
            if s.sprigDp >= Double(sprigMinDp) {
                s.pageDp = Double(page.rounded(.up))
                return s
            }
        }
        return fit(page)
    }
}

/// Step 7, "How Sprig works" (`A14-Onb-Ready`): a 300dp dawn sky with the title at (24, 96),
/// 170dp wide, and Sprig 190dp on the right (`left: 186px` in a 390 frame, so 14dp from the edge)
/// with its top at 92, i.e. its bottom 30dp under the crest at 252.
///
/// As on the Sprig tab (`CollectionSprig`), widths come from the real screen: the title column
/// and Sprig's box never touch; Sprig gives way first, down to `sprigMinDp`. A taller title
/// (large font) moves the crest down, and Sprig with it.
public enum ReadySprig {
    public static let textSideDp = 24
    public static let textTopDp = 96
    public static let textDp = 170
    public static let sprigDp = 190
    public static let sprigMinDp = 140
    public static let sprigEndDp = 14
    public static let gapDp = 4
    public static let designCrestDp = 252
    public static let sprigBelowCrestDp = 30
    public static let textToCrestDp = 12

    public struct Widths: Equatable, Sendable {
        public var textDp: Int
        public var sprigDp: Int

        public init(textDp: Int, sprigDp: Int) {
            self.textDp = textDp
            self.sprigDp = sprigDp
        }
    }

    public static func widths(_ screenDp: Int) -> Widths {
        let room = screenDp - textSideDp - sprigEndDp - gapDp
        let sprig = min(max(room - textDp, sprigMinDp), sprigDp)
        let text = min(room - sprig, textDp)
        return Widths(textDp: text, sprigDp: sprig)
    }

    public static func crestDp(_ textBottomDp: Int) -> Int { max(designCrestDp, textBottomDp + textToCrestDp) }

    /// Sprig's top: its bottom 30dp under the crest, and under the hill at both lower corners.
    public static func sprigTopDp(crestDp: Int, sprigDp: Int, screenDp: Int) -> Int {
        // Single precision, as Android computes it, so the hill rounds up to the same whole dp.
        let right = Float(screenDp - sprigEndDp)
        let left = right - Float(sprigDp)
        let under: Float = HillEdge.bottomUnder(crestDp: Float(crestDp), screenDp: Float(screenDp), left: left, right: right)
        let bottom = max(crestDp + sprigBelowCrestDp, Int(under.rounded(.up)))
        return bottom - sprigDp
    }
}
