// Port of core/domain/HomeLayout.kt.

/// Home's rows (spec, Home): roomy rows for 1 to 3 habits, compact rows from 4. Since #218 the sky
/// is the same compact sky for every count, and everything under the hill scrolls together; only
/// the rows' height follows the count. No habits counts as roomy.
public enum HomeLayout: CaseIterable, Sendable {
    case roomy, compact

    public static let compactFrom = 4

    public static func forHabitCount(_ count: Int) -> HomeLayout { count >= compactFrom ? .compact : .roomy }
}

/// Where Sprig stands in a compact sky (`A2-Home-6.dc.html`), in dp from the top of the sky. The
/// hill's crest is the reference: Sprig keeps its distance to it, so a sky that has to grow for
/// large text moves Sprig with the hill instead of letting it sink behind it. Home (#218) draws a
/// 150dp Sprig and a lower sky than the design; the lock screen and the Sprig tab share the
/// column widths (`compactWidths`).
public enum HomeSprig {
    /// Sprig's size in `A2-Home-6`: 180 on the right.
    public static let designSprigDp = 180

    /// Side padding of the headline column, and Sprig's gap to the right edge.
    public static let textSideDp = 24
    public static let compactSprigEndDp = 14

    /// Space kept between the headline column and Sprig's box.
    public static let compactGapDp = 4

    /// The smallest compact Sprig, for narrow screens.
    public static let compactSprigMinDp = 150

    /// The compact headline column's design width.
    public static let compactTextDp = 180

    /// Widths in the compact layout for a screen `screenDp` wide.
    public struct CompactWidths: Equatable, Sendable {
        public var textDp: Int
        public var sprigDp: Int

        public init(textDp: Int, sprigDp: Int) {
            self.textDp = textDp
            self.sprigDp = sprigDp
        }
    }

    /// The lock screen's and the Sprig tab's columns: the headline column and Sprig share the row
    /// without touching. Sprig's drawing can reach the edge of its box (arms, Celestial's cape), so
    /// the column ends `compactGapDp` before the box rather than tucking under it. The column
    /// keeps its 180dp while there is room; on narrower screens Sprig gives way first (down to
    /// `compactSprigMinDp`), then the column.
    public static func compactWidths(_ screenDp: Int) -> CompactWidths {
        let room = screenDp - textSideDp - compactSprigEndDp - compactGapDp
        let sprig = min(max(room - compactTextDp, compactSprigMinDp), designSprigDp)
        let text = min(room - sprig, compactTextDp)
        return CompactWidths(textDp: text, sprigDp: sprig)
    }

    /// Space kept between the headline block and the crest.
    public static let compactTextToCrestDp = 12

    // Home (#218): the compact sky for every habit count, with a 150dp Sprig and the crest at about 156.

    /// Home's Sprig: about 150dp, to the right of the headline.
    public static let homeSprigDp = 150

    /// Home's crest when the headline block is short: 156dp under the status bar.
    public static let homeCrestDp = 156

    /// Home's columns: Sprig keeps its 150dp and the headline takes the rest of the row.
    public static func homeWidths(_ screenDp: Int) -> CompactWidths {
        CompactWidths(textDp: screenDp - textSideDp - compactSprigEndDp - compactGapDp - homeSprigDp, sprigDp: homeSprigDp)
    }

    /// Home's Sprig top sits this far above the crest with nothing done, so its face shows over the hill.
    public static let homeAboveCrestDp = 100

    /// How far Home's Sprig rises as the habits get done; its bottom stays under the hill at both corners.
    public static let homeRiseDp = 34

    /// Home's Sprig top for a crest at `crestDp`, `done` of `total`.
    public static func homeTopDp(crestDp: Int, done: Int, total: Int) -> Int {
        // Single precision, as Android computes it, so a half rounds the same way.
        let frac: Float = total <= 0 ? 0 : Float(min(max(done, 0), total)) / Float(total)
        return crestDp - homeAboveCrestDp - Int((Float(homeRiseDp) * frac).rounded())
    }

    /// Home's crest for a headline block ending at `textBottomDp`: the block always ends above it.
    public static func homeCrestDp(_ textBottomDp: Int) -> Int { max(homeCrestDp, textBottomDp + compactTextToCrestDp) }
}

/// Home's copy (spec, Home). Final; do not reword here.
public enum HomeCopy {
    private static let words = ["One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]

    public static let promiseKept = "Promise kept."

    /// "One to go." … "Ten to go." while habits are left, "Promise kept." when the day was
    /// finished in time. Everything ticked but some of it after the give-up time borrows the
    /// recap's "Too late to count." (DECISIONS.md, #126).
    public static func headline(total: Int, done: Int, keptOnTime: Bool) -> String {
        let left = max(total - done, 0)
        if total <= 0 { return "Add a habit." }
        if left == 0 { return keptOnTime ? promiseKept : "Too late to count." }
        return "\(words.indices.contains(left - 1) ? words[left - 1] : String(left)) to go."
    }

    /// The line under the headline. The spec's two lines, plus the states Home already told
    /// apart before Daybreak (no habits, past the give-up time, a break running).
    public static func line(total: Int, done: Int, giveUp: String, pastDue: Bool, breakActive: Bool, weeklyMissed: Bool = false) -> String {
        if total <= 0 { return "Nothing locks until you add one." }
        // A must-do session was not logged before the give-up time (story #176).
        if weeklyMissed { return "Apps are open. Today won't count." }
        if done >= total { return "Apps are open. See you tomorrow." }
        if pastDue { return "Apps are open. Today won't count." }
        if breakActive { return "Lock paused for a break. Apps lock again soon." }
        // A no-break space keeps "9:00 pm" on one line.
        return "Apps unlock when you finish, or at \(KotlinText.noBreak(giveUp))."
    }

    public static func streak(_ days: Int) -> String { "\(days) day streak" }

    public static func count(done: Int, total: Int) -> String { "\(done) of \(total)" }

    public static func bestStreak(_ best: Int) -> String { "Best streak \(best)" }

    public static let shieldReady = "Shield ready"
    public static let shieldUsed = "Shield used this week"
    public static let shieldCardTitle = "Your weekly free pass"
    public static let shieldCardReady = "Miss a day and the shield saves your streak. You get a new one every week."
    public static let shieldCardUsed = "You used this week's shield. A new one comes on Monday."

    /// A habit's detail on its row: "30 min", "10 pages"; a once-a-day habit with no unit (or
    /// "times") reads "Once a day", like Add a habit.
    public static func habitDetail(target: Int, unit: String) -> String {
        let u = KotlinText.trim(unit)
        if target > 1 { return KotlinText.trim("\(target) \(u)") }
        if u.isEmpty || u == "times" { return "Once a day" }
        return "1 \(u)"
    }
}
