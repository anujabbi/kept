// Port of core/domain/BreakLayout.kt.

/// How long the break screen counts down before "Unlock" is allowed. Unchanged by Daybreak.
public let breakCountdownSeconds = 60

/// The break countdown, as a function of time rather than of a loop in the view, so it keeps
/// going when the screen is rebuilt (the screen's model keeps when it started).
public enum BreakCountdown {
    /// Seconds left `total` seconds after `startedAtMs`, read at `nowMs` (both on the same monotonic
    /// clock). One whole second must pass for each step, as the old one-second loop did.
    public static func secondsLeft(startedAtMs: Int, nowMs: Int, total: Int = breakCountdownSeconds) -> Int {
        let waited = Int((Double(max(nowMs - startedAtMs, 0)) / 1000.0).rounded(.down))
        return min(max(total - waited, 0), total)
    }

    /// Milliseconds until the next whole second after `startedAtMs`, so the clock ticks on time.
    public static func untilNextTickMs(startedAtMs: Int, nowMs: Int) -> Int {
        let elapsed = max(nowMs - startedAtMs, 0)
        return 1000 - elapsed % 1000
    }

    /// Whole seconds the screen has been open, for analytics.
    public static func secondsWaited(startedAtMs: Int, nowMs: Int) -> Int { max(nowMs - startedAtMs, 0) / 1000 }

    /// "1:00", "0:09", "0:00".
    public static func clock(_ secondsLeft: Int) -> String {
        let s = max(secondsLeft, 0)
        return "\(s / 60):\(KotlinText.twoDigits(s % 60))"
    }
}

/// Sprig loses its colour as the countdown runs (`A4-Break`, `renderVals`): saturation from 1 to
/// 0.25 and the bubble's text alpha from 1 to 0.35, linear in the seconds left.
public enum BreakFade {
    public static let saturationEnd = 0.25
    public static let voiceEnd = 0.35

    private static func fraction(secondsLeft: Int, total: Int) -> Double {
        total <= 0 ? 0 : Double(min(max(secondsLeft, 0), total)) / Double(total)
    }

    public static func saturation(secondsLeft: Int, total: Int = breakCountdownSeconds) -> Double {
        saturationEnd + (1 - saturationEnd) * fraction(secondsLeft: secondsLeft, total: total)
    }

    public static func voiceAlpha(secondsLeft: Int, total: Int = breakCountdownSeconds) -> Double {
        voiceEnd + (1 - voiceEnd) * fraction(secondsLeft: secondsLeft, total: total)
    }
}

/// What breaking costs: the three rows, or the last-resort warning on the fourth break of the week.
public enum BreakCosts: Equatable, Sendable {
    public enum Kind: CaseIterable, Sendable {
        case wilt, streak, breaks
    }

    public struct Row: Equatable, Sendable {
        public var kind: Kind
        public var text: String

        public init(kind: Kind, text: String) {
            self.kind = kind
            self.text = text
        }
    }

    case normal(rows: [Row])

    case lastResort(callout: String, line: String)

    /// `level` and `streakDays` are Sprig's now, `breaksLeft` the breaks left this week before
    /// this one (the row shows one fewer: what is left after it), `overCap` whether this break is
    /// past the weekly cap.
    public static func of(level: Int, streakDays: Int, breaksLeft: Int, overCap: Bool) -> BreakCosts {
        if overCap {
            return .lastResort(callout: BreakCopy.lastResort, line: BreakCopy.writtenOff(streakDays))
        }
        var rows = [Row(kind: .wilt, text: BreakCopy.wilt(level))]
        if streakDays > 0 { rows.append(Row(kind: .streak, text: BreakCopy.streakStays(streakDays))) }
        // A cost: how many are left once this break is taken.
        rows.append(Row(kind: .breaks, text: BreakCopy.breaksLeft(max(breaksLeft - 1, 0))))
        return .normal(rows: rows)
    }
}

/// The break screen's copy (spec, Break the lock). Final; do not reword here.
public enum BreakCopy {
    public static let headline = "Break the lock?"
    public static let plea = "Don't let me wilt."
    public static let costsTitle = "What it costs"
    public static let goBack = "Never mind, go back"
    public static let lastResort = "This is your fourth break this week, the last resort."

    /// Sprig at the lowest level cannot drop one, so the row says only what does happen (DECISIONS.md, #128).
    public static func wilt(_ level: Int) -> String {
        level > LevelRules.floor ? "Sprig drops a level and wilts until tomorrow." : "Sprig wilts until tomorrow."
    }

    public static func streakStays(_ days: Int) -> String { "Your \(days) day streak stays." }

    public static func breaksLeft(_ left: Int) -> String { "\(left) of \(BreakCap.maxPerRollingWeek) breaks left this week." }

    public static func writtenOff(_ streakDays: Int) -> String {
        streakDays > 0
            ? "Today is written off. It won't count toward your \(streakDays) day streak, and your shield can't save it."
            : "Today is written off. It won't count toward your streak, and your shield can't save it."
    }

    public static func clockLabel(_ secondsLeft: Int) -> String { secondsLeft > 0 ? "You can unlock in" : "You can unlock now" }

    public static func unlockLabel(secondsLeft: Int, minutes: Int) -> String {
        secondsLeft > 0 ? "Unlock anyway (\(secondsLeft)s)" : "Unlock for \(minutes) min"
    }
}

/// Where things stand on the break screen, in dp from the top of the sky below the status bar
/// (`A4-Break`): a 360dp overcast sky whose hill's crest is at 312, the headline at 60 in a 190dp
/// column, the bubble at (20, 178), and Sprig 230dp at (166, 116), its right edge 6dp past the
/// screen's on the 390dp artboard.
///
/// The crest is the reference, as on Home and Lock. A short screen (360 × 640) brings the crest up,
/// down to `crestMinDp`, and Sprig shrinks with it; a narrow one shrinks Sprig to keep the
/// headline column; a tall headline or bubble (large font) moves the crest down.
public enum BreakSprig {
    public static let designCrestDp = 312
    public static let crestMinDp = 216
    public static let textTopDp = 60
    public static let textWidthDp = 190
    public static let textSideDp = 24
    public static let bubbleLeftDp = 20
    public static let designBubbleTopDp = 178
    public static let sizeDp = 230
    public static let sizeMinDp = 170
    public static let designLeftDp = 166
    public static let designTopDp = 116

    /// Sprig's box runs this far past the right edge, as on the 390dp artboard (166 + 230 − 390).
    public static let rightOverhangDp = 6

    /// Sprig's box bottom sits this far below the crest (116 + 230 − 312), behind the hill.
    public static let belowCrestDp = 34

    /// Everything from the crest down on the artboard: 844 − 312.
    public static let designBelowCrestDp = 844 - designCrestDp

    /// Least gap from the headline to the bubble, and from the bubble to the crest.
    public static let textGapDp = 12
    public static let bubbleToCrestDp = 24

    /// The rise starts this far down (`spRise`: `translateY(260px)`).
    public static let riseFromDp = 260

    /// Screens shorter than this between the bars (360 × 640) use the compact page: a 60sp clock,
    /// 8dp between cost rows and a 16dp footer margin, so the clock shows above the buttons with
    /// little or no scrolling (DECISIONS.md, #128).
    public static let compactBelowDp = 760

    public static func compact(_ heightDp: Int) -> Bool { heightDp < compactBelowDp }

    public struct Spot: Equatable, Sendable {
        public var crestDp: Int
        public var sprigDp: Int
        public var sprigTopDp: Int
        public var sprigLeftDp: Int
        public var bubbleTopDp: Int
        public var bubbleMaxWidthDp: Int

        public init(crestDp: Int, sprigDp: Int, sprigTopDp: Int, sprigLeftDp: Int, bubbleTopDp: Int, bubbleMaxWidthDp: Int) {
            self.crestDp = crestDp
            self.sprigDp = sprigDp
            self.sprigTopDp = sprigTopDp
            self.sprigLeftDp = sprigLeftDp
            self.bubbleTopDp = bubbleTopDp
            self.bubbleMaxWidthDp = bubbleMaxWidthDp
        }
    }

    /// The layout for a screen `widthDp` wide with `heightDp` between the system bars, a headline
    /// block ending at `textBottomDp` and a bubble `bubbleHeightDp` tall.
    public static func spot(widthDp: Int, heightDp: Int, textBottomDp: Int, bubbleHeightDp: Int) -> Spot {
        let forHeight = min(max(heightDp - designBelowCrestDp, crestMinDp), designCrestDp)
        let crest = max(forHeight, textBottomDp + textGapDp + bubbleHeightDp + bubbleToCrestDp)
        // Sprig keeps the design's top (116) and its bottom 34dp below the crest while it can.
        let size = max(
            min(min(max(crest + belowCrestDp - designTopDp, sizeMinDp), sizeDp), widthDp + rightOverhangDp - designLeftDp),
            sizeMinDp
        )
        let left = widthDp + rightOverhangDp - size
        let bubbleTop = max(textBottomDp + textGapDp, crest - (designCrestDp - designBubbleTopDp))
        // The bubble's tail points at Sprig's side but stops short of its body (x = 16 of 120), for
        // the largest Sprig this width allows, so the width never depends on the bubble's own
        // height. A large font wraps the plea rather than cover Sprig.
        let largest = max(min(sizeDp, widthDp + rightOverhangDp - designLeftDp), sizeMinDp)
        // Single precision, as Android computes it, so the whole dp it is cut to is the same.
        let bodyLeft = Float(widthDp + rightOverhangDp) - Float(largest) * (120 - bodyLeftUnits) / 120
        let bubbleMax = Int(bodyLeft) - bubbleLeftDp - bodyClearanceDp
        return Spot(
            crestDp: crest, sprigDp: size, sprigTopDp: crest + belowCrestDp - size, sprigLeftDp: left,
            bubbleTopDp: bubbleTop, bubbleMaxWidthDp: bubbleMax
        )
    }

    private static let bodyLeftUnits: Float = 16
    private static let bodyClearanceDp = 2
}
