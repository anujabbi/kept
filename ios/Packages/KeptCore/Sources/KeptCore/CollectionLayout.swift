// Port of core/domain/CollectionLayout.kt.

/// The Sprig tab (spec, Collection; `A6-Collection.dc.html`): the current form on a Tide sky and a
/// grid of all seven forms.
public enum FormStatus: CaseIterable, Sendable {
    case reached, current, locked
}

/// One card in the forms grid. Only a `FormStatus.locked` form cannot be tapped.
public struct FormTile: Equatable, Sendable {
    public var form: SprigForm
    public var status: FormStatus

    public init(form: SprigForm, status: FormStatus) {
        self.form = form
        self.status = status
    }

    public var tappable: Bool { status != .locked }
}

public enum CollectionForms {
    /// Every form reached, each counted once: the current form and those below it, plus any form a
    /// gallery entry records (a form reached before a streak reset stays reached). The gallery can
    /// hold a form more than once (it was reached twice), which must not count twice (QA on #125).
    public static func reached(gallery: some Sequence<SprigForm>, current: SprigForm) -> Set<SprigForm> {
        Set(SprigForm.allCases.filter { $0.streakThreshold <= current.streakThreshold }).union(gallery)
    }

    /// "{k} of 7 reached": the number of distinct forms reached.
    public static func reachedCount(gallery: some Sequence<SprigForm>, current: SprigForm) -> Int {
        reached(gallery: gallery, current: current).count
    }

    /// All seven forms in order, each reached, current or locked.
    public static func tiles(gallery: some Sequence<SprigForm>, current: SprigForm) -> [FormTile] {
        let got = reached(gallery: gallery, current: current)
        return SprigForm.allCases.map { f in
            FormTile(form: f, status: f == current ? .current : got.contains(f) ? .reached : .locked)
        }
    }
}

/// The Sprig tab's copy (spec, Collection; `A6-Collection`). Final; do not reword here.
public enum CollectionCopy {
    public static let forms = "Forms"
    public static let finalForm = "Final form"
    public static let youAreHere = "You are here"
    public static let reached = "Reached"

    public static func day(_ streak: Int) -> String { "Day \(streak) of your streak" }

    public static func reached(_ count: Int) -> String { "\(count) of \(SprigForm.allCases.count) reached" }

    /// "{Next} in {n} days", or "Final form" at Celestial. One day left reads "in 1 day"
    /// (DECISIONS.md, #131). Words are joined by no-break spaces: a pill never wraps.
    public static func nextPill(_ streak: Int) -> String {
        let s = max(streak, 0)
        guard let next = SprigForm.next(SprigForm.forStreak(s)) else { return finalForm }
        let n = next.streakThreshold - s
        return KotlinText.noBreak("\(next.displayName) in \(n) \(n == 1 ? "day" : "days")")
    }

    /// The second line of a card: "You are here", "Reached" or "Day {n}".
    public static func note(_ tile: FormTile) -> String {
        switch tile.status {
        case .current: youAreHere
        case .reached: reached
        case .locked: "Day \(tile.form.streakThreshold)"
        }
    }

    /// What VoiceOver reads for a card.
    public static func description(_ tile: FormTile) -> String {
        switch tile.status {
        case .current: "\(tile.form.displayName), you are here"
        case .reached: "\(tile.form.displayName), reached"
        case .locked: "\(tile.form.displayName), locked, unlocks at day \(tile.form.streakThreshold)"
        }
    }
}

/// Where the headline and Sprig sit on the Tide sky, in dp from the top of the sky below the
/// status bar (`A6-Collection`): a 300dp sky whose hill crest is at 252, the headline column 180dp
/// wide at (24, 56), and Sprig 200dp on the right, its top at 56 (its bottom 4dp under the crest).
///
/// Widths come from the real screen, as on compact Home (`HomeSprig.compactWidths`): the column
/// and Sprig's box never touch, because Sprig's drawing can reach the edge of its box. Sprig gives
/// way first, down to `sprigMinDp`, then the column. The crest moves down when the headline
/// block grows (large font), and Sprig moves with it so the hill still hides its lower body.
public enum CollectionSprig {
    public static let textSideDp = 24
    public static let textTopDp = 56
    public static let textDp = 180
    public static let sprigDp = 200
    public static let sprigMinDp = 150
    /// Sprig's box ends 4dp from the right edge (`left: 186px` + 200 in a 390 frame).
    public static let sprigEndDp = 4
    /// Space kept between the headline column and Sprig's box.
    public static let gapDp = 4
    public static let designCrestDp = 252
    /// Sprig's bottom sits this far below the crest.
    public static let sprigBelowCrestDp = 4
    /// Space kept between the bottom of the headline block and the crest.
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

    /// The crest for a headline block ending at `textBottomDp`; never above the design's.
    public static func crestDp(_ textBottomDp: Int) -> Int { max(designCrestDp, textBottomDp + textToCrestDp) }

    /// Sprig's top for a crest at `crestDp` on a screen `screenDp` wide. Sprig's bottom keeps the
    /// design's 4dp under the crest, and a smaller Sprig keeps its bottom there too. Sprig's
    /// drawing is clipped at its box's bottom, and Sprig stands off-centre where the hill has
    /// already curved down, so the bottom also goes at least `underHillDp` under the hill at
    /// both lower corners: the hill always hides its lower body (DECISIONS.md, #131).
    public static func sprigTopDp(crestDp: Int, sprigDp: Int, screenDp: Int) -> Int {
        // Single precision, as Android computes it, so the hill rounds up to the same whole dp.
        let right = Float(screenDp - sprigEndDp)
        let left = right - Float(sprigDp)
        let lowest: Float = max(hill(crestDp: crestDp, screenDp: screenDp, x: left), hill(crestDp: crestDp, screenDp: screenDp, x: right))
        let bottom = max(crestDp + sprigBelowCrestDp, Int(lowest.rounded(.up)) + underHillDp)
        return bottom - sprigDp
    }

    /// How far below the hill's edge Sprig's bottom corners sit, at least.
    public static let underHillDp = 2

    /// The hill's top edge at `x`: the foundation's ellipse `(-60, crest, width + 60, crest + 96)`
    /// (spec, The hill).
    public static func hillDp(crestDp: Int, screenDp: Int, x: Double) -> Double {
        hill(crestDp: crestDp, screenDp: screenDp, x: x)
    }

    private static func hill<F: BinaryFloatingPoint>(crestDp: Int, screenDp: Int, x: F) -> F {
        let hillOverhangDp: F = 60
        let hillRadiusDp: F = 48
        let a = F(screenDp) / 2 + hillOverhangDp
        let k = min(max((x - F(screenDp) / 2) / a, -1), 1)
        return F(crestDp) + hillRadiusDp - hillRadiusDp * (1 - k * k).squareRoot()
    }
}
