// Port of core/domain/RecapLayout.kt.

/// What a closed day came to, as the recap tells it (spec, Recap, outcome table). `streakKept` is
/// the table's "Streak" column: the first three keep the streak, the last three reset it.
public enum RecapOutcome: CaseIterable, Sendable {
    case kept, shield, lockOff, slipped, tooLate, writtenOff

    public var streakKept: Bool {
        switch self {
        case .kept, .shield, .lockOff: true
        case .slipped, .tooLate, .writtenOff: false
        }
    }

    /// The outcome for a day record, in this order: a counted day
    /// is kept; a day the lock was off (and not also written off) cost nothing (issue #2); then
    /// written off, which the shield cannot save (issue #143: a record from an older build may
    /// still carry the shield flag); then the shield; then too late, which is everything ticked
    /// with nothing else gone wrong, so only the give-up time can have cost it (issue #7);
    /// anything else slipped. A day whose must-do weekly session was not logged in time
    /// (`weeklyMissed`, story #176) is never "too late": its habits may all have been on time,
    /// so it slipped, and the line names the goal.
    public static func of(
        counted: Bool,
        unprotected: Bool,
        writtenOff: Bool,
        shieldConsumed: Bool,
        habitsDone: Int,
        habitsTotal: Int,
        weeklyMissed: Bool = false
    ) -> RecapOutcome {
        if counted { return .kept }
        if unprotected && !writtenOff { return .lockOff }
        if writtenOff { return .writtenOff }
        if shieldConsumed { return .shield }
        if habitsTotal > 0 && habitsDone >= habitsTotal && !weeklyMissed { return .tooLate }
        return .slipped
    }
}

/// The recap's copy (spec, Recap). Final; do not reword here.
public enum RecapCopy {
    public static let nothing = "Nothing recorded."
    public static let share = "Share this look"
    public static let seeSprigs = "See my Sprigs"
    public static let done = "Done"
    public static let habitsDone = "habits done"

    public static func headline(_ o: RecapOutcome) -> String {
        switch o {
        case .kept: "Promise kept."
        case .shield: "Shield saved it."
        case .lockOff: "The lock was off."
        case .slipped: "The promise slipped."
        case .tooLate: "Too late to count."
        case .writtenOff: "Day written off."
        }
    }

    /// The line under the headline, with the real streak `streak` (the day's end). A reset outcome
    /// only says "Streak reset." when this day took a live streak to 0 (`reset`, issue #16); a day
    /// that slipped with the streak already at 0 says what happened without claiming a reset. A
    /// lock-off day with no streak to keep does not promise a "0-day streak" (DECISIONS.md, #129).
    ///
    /// `weeklyMissed` names the weekly goals whose must-do session was not logged in time (story
    /// #176). A slipped or shielded day starts with them: "Exercise wasn't logged in time. Streak
    /// reset. Tomorrow is fresh."
    public static func line(o: RecapOutcome, streak: Int, reset: Bool, weeklyMissed: [String] = []) -> String {
        let line = outcomeLine(o: o, streak: streak, reset: reset)
        let explains = !weeklyMissed.isEmpty && (o == .slipped || o == .shield)
        return explains ? "\(WeeklyMissedCopy.sentence(weeklyMissed)) \(line)" : line
    }

    private static func outcomeLine(o: RecapOutcome, streak: Int, reset: Bool) -> String {
        switch o {
        case .kept:
            "\(streak) \(days(streak)) running."
        case .shield:
            "Your weekly shield kept the \(streak)-day streak alive."
        case .lockOff:
            streak > 0
                ? "That one is on us. Today does not count, but your \(streak)-day streak is safe."
                : "That one is on us. Today does not count."
        case .slipped:
            reset ? "Streak reset. Tomorrow is fresh." : "Tomorrow is fresh."
        case .tooLate:
            reset
                ? "Everything got ticked after the give-up time. Streak reset."
                : "Everything got ticked after the give-up time."
        case .writtenOff:
            reset
                ? "A fourth break this week. Streak reset, and the shield could not save it."
                : "A fourth break this week, so today does not count."
        }
    }

    public static func pose(_ o: RecapOutcome) -> SprigPose {
        switch o {
        case .kept: .cheer
        case .shield, .lockOff: .idle
        default: .droop
        }
    }

    /// "2 of 2": the stat's value, with no-break spaces so it never wraps.
    public static func done(done: Int, total: Int) -> String { "\(done)\u{00A0}of\u{00A0}\(total)" }

    public static func brokenLabel(_ n: Int) -> String { n == 1 ? "lock broken" : "locks broken" }

    public static func nextLine(next: SprigForm, daysLeft: Int) -> String { "\(next.displayName) in \(daysLeft) \(days(daysLeft))" }

    public static func dayCount(day: Int, target: Int) -> String { "Day \(day) of \(target)" }

    public static func finalForm(_ form: SprigForm) -> String { "Sprig is \(form.displayName), the final form." }

    private static func days(_ n: Int) -> String { n == 1 ? "day" : "days" }
}

/// The recap's progress card: where the streak stands between the current form and the next.
/// The bar spans the days between the two forms' thresholds, with one dot for each day inside the
/// span, a fill to today and, on a kept day, a fill that grows from yesterday (`A5-Recap`).
public enum RecapProgress: Equatable, Sendable {
    public struct Toward: Equatable, Sendable {
        public var from: SprigForm
        public var to: SprigForm
        /// The streak: "Day {day} of {target}".
        public var day: Int
        public var target: Int
        /// Days between the two forms, and how many of them are behind.
        public var span: Int
        public var into: Int
        /// Where the fill starts (yesterday on a kept day) and ends (today), 0 to 1.
        public var fromFraction: Double
        public var toFraction: Double
        /// Each day inside the span: where it sits on the bar, and whether it is behind.
        public var dots: [Dot]

        public init(
            from: SprigForm,
            to: SprigForm,
            day: Int,
            target: Int,
            span: Int,
            into: Int,
            fromFraction: Double,
            toFraction: Double,
            dots: [Dot]
        ) {
            self.from = from
            self.to = to
            self.day = day
            self.target = target
            self.span = span
            self.into = into
            self.fromFraction = fromFraction
            self.toFraction = toFraction
            self.dots = dots
        }

        public var daysLeft: Int { target - day }
    }

    public struct Dot: Equatable, Sendable {
        public var fraction: Double
        public var reached: Bool

        public init(fraction: Double, reached: Bool) {
            self.fraction = fraction
            self.reached = reached
        }
    }

    case toward(Toward)

    case final(form: SprigForm)

    /// The card for a streak of `streak` days. `grows` is set on a kept day: the fill starts a
    /// day back. A day that just reached a form starts its new span at 0 with nothing to grow
    /// from, as in the design (`max(0, into − 1)`).
    public static func of(streak: Int, grows: Bool) -> RecapProgress {
        let s = max(streak, 0)
        let from = SprigForm.forStreak(s)
        guard let to = SprigForm.next(from) else { return .final(form: from) }
        let span = to.streakThreshold - from.streakThreshold
        let into = s - from.streakThreshold
        let toFraction = Double(into) / Double(span)
        let fromFraction = grows ? Double(max(into - 1, 0)) / Double(span) : toFraction
        let dots = (1..<span).map { k in Dot(fraction: Double(k) / Double(span), reached: k <= into) }
        return .toward(Toward(
            from: from, to: to, day: s, target: to.streakThreshold, span: span, into: into,
            fromFraction: fromFraction, toFraction: toFraction, dots: dots
        ))
    }
}

/// Where Sprig stands on the recap, in dp from the top of the sky below the status bar
/// (`A5-Recap`): a 400dp sky whose hill crest is at 352, the headline at 60, and Sprig 250dp
/// centred, its top at 150 on a kept day (202 above the crest) and 172 otherwise (180 above).
///
/// The crest is the reference, as on Home and Break. A short screen brings it up so the page
/// below fits, and Sprig shrinks with it (down to `sizeMinDp`) before the crest moves; a tall
/// headline (large font) moves it down so Sprig's box always clears the text by `clearanceDp`.
public enum RecapSprig {
    public static let designCrestDp = 352
    public static let textTopDp = 60
    public static let textSideDp = 24
    public static let sizeDp = 250
    /// Still over 100dp, so Sprig keeps its touch interactions.
    public static let sizeMinDp = 110
    public static let clearanceDp = 8

    /// Least space between the progress card and the buttons (the design's `flex: 1`).
    public static let minGapDp = 16

    /// Screens shorter than this between the bars (360 × 640) use the compact page: 12dp above
    /// the card instead of 24 and a 16dp footer margin instead of 28, so the buttons show at font
    /// 1.0 without scrolling (DECISIONS.md, #129).
    public static let compactBelowDp = 760
    public static let compactCardGapDp = 12
    public static let compactFooterDp = 16

    public static func compact(_ heightDp: Int) -> Bool { heightDp < compactBelowDp }

    public static func designTopDp(_ kept: Bool) -> Int { kept ? 150 : 172 }

    public static func aboveCrestDp(_ kept: Bool) -> Int { designCrestDp - designTopDp(kept) }

    public static func headlineSp(_ kept: Bool) -> Int { kept ? 52 : 40 }

    public struct Spot: Equatable, Sendable {
        public var crestDp: Int
        public var sprigDp: Int
        public var sprigTopDp: Int
        public var sprigLeftDp: Int

        public init(crestDp: Int, sprigDp: Int, sprigTopDp: Int, sprigLeftDp: Int) {
            self.crestDp = crestDp
            self.sprigDp = sprigDp
            self.sprigTopDp = sprigTopDp
            self.sprigLeftDp = sprigLeftDp
        }
    }

    /// The layout for a screen `widthDp` wide with `heightDp` between the system bars, a headline
    /// block ending at `textBottomDp` and `belowCrestDp` of page needed under the crest (hill,
    /// stats, card, gap and buttons). Sprig keeps the design's share above the crest at every size,
    /// so its lower body stays behind the hill.
    public static func spot(widthDp: Int, heightDp: Int, textBottomDp: Int, belowCrestDp: Int, kept: Bool) -> Spot {
        let above = aboveCrestDp(kept)
        let room = min(heightDp - belowCrestDp, designCrestDp)
        // Single precision, as Android computes it, so the cut and the rounding to whole dp match.
        let forRoom = Int(Float(room - textBottomDp - clearanceDp) * Float(sizeDp) / Float(above))
        let size = min(max(forRoom, sizeMinDp), min(sizeDp, widthDp))
        let sprigAbove = Int((Float(above) * Float(size) / Float(sizeDp)).rounded())
        let crest = max(room, textBottomDp + clearanceDp + sprigAbove)
        return Spot(crestDp: crest, sprigDp: size, sprigTopDp: crest - sprigAbove, sprigLeftDp: (widthDp - size) / 2)
    }
}

/// The kept-day moment (`A5-Recap` keyframes), as functions of the milliseconds since the screen
/// opened, so the view only reads a clock: 14 petals fall once, the bar grows from yesterday
/// to today and the knob pops. With reduce motion none of it plays.
public enum RecapMotion {
    /// `.grow`: 1.2s after 0.9s.
    public static let growMs = 1200
    public static let growDelayMs = 900

    /// `.knob`: 0.5s after 2s, scale 1 → 1.35 → 1.
    public static let popMs = 500
    public static let popDelayMs = 2000
    public static let popScale = 1.35

    /// `.petal`: 14 petals, 2.6s each, falling 380dp and turning 320°, fading out from 80%. The
    /// script: `x = 12 + (i × 53) % 360`, colour `i % 5`, delay `((i × 37) % 11) / 10` s.
    public static let shower = PetalShower.of(
        count: 14, x0: 12, xStep: 53, xMod: 360, delayStep: 37, delayMod: 11,
        durationMs: 2600, fallDp: 380, turnDeg: 320, fadeOutFrom: 0.8
    )

    public static var petals: [PetalShower.Petal] { shower.petals }

    /// When the last petal has fallen.
    public static let petalsEndMs = shower.endMs

    /// Everything is over by then.
    public static let endMs = max(petalsEndMs, popDelayMs + popMs, growDelayMs + growMs)

    public static func petalProgress(p: PetalShower.Petal, ms: Int) -> Double? { shower.progress(p: p, ms: ms) }

    public static func petalAlpha(_ t: Double) -> Double { shower.alpha(t) }

    /// The grow's linear progress, 0 to 1 (ease it in the UI).
    public static func growProgress(_ ms: Int) -> Double { min(max(Double(ms - growDelayMs) / Double(growMs), 0), 1) }

    /// The pop's linear progress, 0 to 1, split at the 50% keyframe.
    public static func popProgress(_ ms: Int) -> Double { min(max(Double(ms - popDelayMs) / Double(popMs), 0), 1) }

    /// The knob's scale for a pop at linear progress `t`, each half eased by `ease`
    /// (`cubic-bezier(.3, 1.8, .5, 1)`) as a CSS keyframe segment is.
    public static func knobScale(t: Double, ease: (Double) -> Double) -> Double {
        if t <= 0 || t >= 1 { return 1 }
        if t < 0.5 { return 1 + (popScale - 1) * ease(t / 0.5) }
        return popScale - (popScale - 1) * ease((t - 0.5) / 0.5)
    }
}
