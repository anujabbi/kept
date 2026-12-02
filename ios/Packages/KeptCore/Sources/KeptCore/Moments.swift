// Port of core/domain/Moments.kt.

/// When the "Promise kept" moment plays (spec, Moments; issue #130). It plays once per day,
/// whether the day was finished in KEPT or on the lock screen, and only for a day that counts:
/// every habit ticked before the give-up time.
///
/// Two dates are stored: `celebrationPendingDate`, set when a day is finished in KEPT (or from a
/// notification) and waiting for KEPT to be open, and `celebrationShownDate`, the day the moment
/// last played on either surface.
public enum MomentRules {
    /// The tick finished the day and it counts: everything ticked, the last one before the give-up time.
    public static func finishedInTime(allDoneNow: Bool, beforeDue: Bool) -> Bool { allDoneNow && beforeDue }

    /// KEPT shows the moment: today is pending, it has not played today, and the day counts.
    public static func dueInKept(pendingDate: String?, shownDate: String?, today: String, allDoneOnTime: Bool) -> Bool {
        pendingDate == today && shownDate != today && allDoneOnTime
    }

    /// The moment may play now (on either surface) only if it has not played today.
    public static func mayPlay(shownDate: String?, today: String) -> Bool { shownDate != today }

    /// The lock screen stands the moment in for a tick that may finish the day (`remaining` at most
    /// 1), so the gold open state does not flash first. Only while today's moment can still play
    /// (`shownDate`, as stored) and at most once per day (`standInDate`, remembered by the screen
    /// itself, because the stored date is only written after the tick: an undo and re-tick right
    /// after carrying on must not stand it in again, QA on PR #144).
    public static func lockStandsIn(remaining: Int, shownDate: String?, standInDate: String?, today: String) -> Bool {
        remaining <= 1 && mayPlay(shownDate: shownDate, today: today) && standInDate != today
    }

    /// After the lock screen's claim comes back: the moment goes up if this tick `claimed` it and the
    /// user has not already carried on today (`carriedOnDate`), perhaps while the tick was in flight.
    public static func lockRaisesAfterClaim(claimed: Bool, carriedOnDate: String?, today: String) -> Bool {
        claimed && carriedOnDate != today
    }

    /// What a finished day leaves pending for KEPT. Nothing when the lock screen plays the moment
    /// itself (`shownHere`) or it already played today; otherwise today, for KEPT to show.
    public static func pendingAfterFinish(shownHere: Bool, shownDate: String?, today: String) -> String? {
        shownHere || shownDate == today ? nil : today
    }
}

/// The "Promise kept" moment's copy (`A16-Celebrate`). Final; do not reword here.
public enum CelebrationCopy {
    public static let headline = "Promise kept."
    public static let carryOn = "Tap to carry on"

    /// Today is day `streakDays + 1` of the streak: the streak counts it at rollover.
    public static func streakDay(_ streakDays: Int) -> Int { streakDays + 1 }

    public static func line(_ day: Int) -> String { "Day \(day) of your streak. Apps are open." }

    /// What VoiceOver reads for the whole moment (the design's button label, with the line).
    public static func spoken(_ day: Int) -> String { "\(headline) \(line(day)) \(carryOn)." }
}

/// The "Sprig evolves" moment's copy (`A17-Evolve`, issue #130). Final; do not reword here.
public enum EvolveCopy {
    public static let share = "Share"
    public static let carryOn = "Carry on"

    public static func kept(_ days: Int) -> String { days == 1 ? "1 day kept" : "\(days) days kept" }

    public static func headline(_ form: SprigForm) -> String { "Sprig is now \(form.displayName)" }

    /// The outfit as the moment names it (issue #130's list; shorter than `SprigOutfit.description`).
    public static func outfit(_ form: SprigForm) -> String {
        switch form {
        case .sprig: "none"
        case .bud: "a red scarf"
        case .bloom: "a yellow cardigan"
        case .thicket: "a scarf and a cardigan"
        case .grove: "a leaf crown"
        case .ancient: "round glasses and a beard"
        case .celestial: "a starry cape and a halo"
        }
    }

    /// "New outfit: {description}. Next up is {next}, at day {day}."; the final form has no "Next up".
    public static func line(_ form: SprigForm) -> String {
        let outfit = "New outfit: \(Self.outfit(form))."
        guard let next = SprigForm.next(form) else { return outfit }
        return "\(outfit) Next up is \(next.displayName), at day \(next.streakThreshold)."
    }
}

/// The two moments' motion (`A16-Celebrate`, `A17-Evolve` keyframes) as functions of the
/// milliseconds since the moment opened. Sprig pops up, a ring grows and fades behind it, and 18
/// petals fall once. With reduce motion none of it plays and the moment shows its end state: Sprig
/// in place, no ring, no petals.
public enum MomentMotion {
    /// `.pop`: 0.7s after 0.15s, from 120dp lower at 0.6 scale and transparent.
    public static let popMs = 700
    public static let popDelayMs = 150
    public static let popFromYDp = 120.0
    public static let popFromScale = 0.6

    /// `.ring`: 1.4s after 0.5s, ease-out, scale 0.4 → 1.6 and opacity 0.9 → 0.
    public static let ringMs = 1400
    public static let ringDelayMs = 500
    public static let ringFromScale = 0.4
    public static let ringToScale = 1.6
    public static let ringFromAlpha = 0.9

    /// `.petal` in both moments: 18 petals, `x = 8 + (i × 47) % 370`, delay `((i × 29) % 13) / 10` s, 2.8s, 860dp, 360°.
    public static let shower = PetalShower.of(
        count: 18, x0: 8, xStep: 47, xMod: 370, delayStep: 29, delayMod: 13,
        durationMs: 2800, fallDp: 860, turnDeg: 360, fadeOutFrom: 0.85
    )

    /// Everything is over by then.
    public static let endMs = max(shower.endMs, popDelayMs + popMs, ringDelayMs + ringMs)

    /// The pop's linear progress, 0 to 1 (ease it in the UI). `both` holds the start during the delay.
    public static func popProgress(_ ms: Int) -> Double { min(max(Double(ms - popDelayMs) / Double(popMs), 0), 1) }

    /// The ring's linear progress, 0 to 1.
    public static func ringProgress(_ ms: Int) -> Double { min(max(Double(ms - ringDelayMs) / Double(ringMs), 0), 1) }

    public struct Pop: Equatable, Sendable {
        public var yDp: Double
        public var scale: Double
        public var alpha: Double

        public init(yDp: Double, scale: Double, alpha: Double) {
            self.yDp = yDp
            self.scale = scale
            self.alpha = alpha
        }
    }

    /// Sprig's offset, scale and opacity at eased pop progress `e` (which may overshoot 1).
    public static func pop(_ e: Double) -> Pop {
        Pop(
            yDp: popFromYDp * (1 - e),
            scale: popFromScale + (1 - popFromScale) * e,
            alpha: min(max(e, 0), 1)
        )
    }

    public static func ringScale(_ e: Double) -> Double { ringFromScale + (ringToScale - ringFromScale) * e }
    public static func ringAlpha(_ e: Double) -> Double { min(max(ringFromAlpha * (1 - e), 0), 1) }
}

/// How big the moment's Sprig is drawn. The design's size (260 for "Promise kept", 280 for the
/// evolution) when it fits; on a short screen or at a large font it shrinks to the room the text
/// leaves, down to `minDp` (still interactive), and past that the page scrolls.
public enum MomentFit {
    public static let celebrateDp = 260
    public static let evolveDp = 280
    public static let minDp = 110

    /// Sprig's size for `heightDp` of screen when everything but Sprig takes `restDp`.
    public static func sprigDp(designDp: Int, heightDp: Int, restDp: Int, widthDp: Int) -> Int {
        max(min(heightDp - restDp, min(designDp, widthDp)), minDp)
    }
}
