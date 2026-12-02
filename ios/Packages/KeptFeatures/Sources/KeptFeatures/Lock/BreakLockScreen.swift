// Port of feature/lock/BreakLockScreen.kt.

import KeptCore
import KeptUI
import SwiftUI

private typealias D = DaybreakColors

/// The page's intro (`A4-Break` keyframes) as functions of the milliseconds since it opened, so a
/// test can ask where things are at any moment and a render can be pinned to one. On Android these
/// are two `Animatable`s started when the screen is composed.
enum BreakIntro {
    /// `spRise`: `cubic-bezier(.3, 1.4, .5, 1)`, 1s after 0.3s.
    static let riseEasing = CubicBezierEasing(0.3, 1.4, 0.5, 1)
    static let riseMs = 1000
    static let riseDelayMs = 300

    /// `bubPop`: `cubic-bezier(.3, 1.6, .5, 1)`, 0.4s at 1.2s, from scale 0.3 and opacity 0.
    static let popEasing = CubicBezierEasing(0.3, 1.6, 0.5, 1)
    static let popMs = 400
    static let popDelayMs = 1200
    static let popFromScale = 0.3

    /// Everything is in place by then.
    static let endMs = max(riseDelayMs + riseMs, popDelayMs + popMs)

    /// How far below its place Sprig stands, in points: `BreakSprig.riseFromDp` until the rise
    /// starts, 0 once it is over, a little above 0 on the way (the curve overshoots).
    static func riseDp(_ ms: Int) -> Double {
        let t = min(max(Double(ms - riseDelayMs) / Double(riseMs), 0), 1)
        return Double(BreakSprig.riseFromDp) * (1 - riseEasing.transform(t))
    }

    /// The bubble's scale about its bottom right corner, and its opacity.
    static func pop(_ ms: Int) -> (scale: Double, alpha: Double) {
        let t = min(max(Double(ms - popDelayMs) / Double(popMs), 0), 1)
        let p = popEasing.transform(t)
        return (popFromScale + (1 - popFromScale) * p, min(max(p, 0), 1))
    }
}

/// The clock on a short screen (`BreakSprig.compact`); 84pt elsewhere.
private let compactTimerSp = 60.0

/// On a short screen the page starts this far up into the hill. The hill is cream from 16pt below
/// its crest at the screen's edges (and higher towards the middle), and the sky ends 52pt below
/// the crest, so text lifted 24pt still sits on cream, never on the sky.
private let compactLift = 24.0

/// `transition: filter 1s linear` and `opacity 1s linear`: each second's fade runs over that second.
private let fadeMs = 1000

/// What the break page says for a state and a second of the countdown, worked out here so the
/// view only draws it and a test can read it.
struct BreakFace: Equatable {
    var costs: BreakCosts
    var clockLabel: String
    var clock: String
    var unlock: String
    /// "Unlock" can be tapped only once the minute is over.
    var unlockEnabled: Bool
    /// Sprig's colour and the plea's opacity at this second.
    var saturation: Double
    var voice: Double

    static func of(state: LockUi, secondsLeft: Int, total: Int = breakCountdownSeconds) -> BreakFace {
        BreakFace(
            costs: BreakCosts.of(level: state.sprig.level, streakDays: state.sprig.streakDays, breaksLeft: state.breaksLeft, overCap: state.overCap),
            clockLabel: BreakCopy.clockLabel(secondsLeft),
            clock: BreakCountdown.clock(secondsLeft),
            unlock: BreakCopy.unlockLabel(secondsLeft: secondsLeft, minutes: state.breakMinutes),
            unlockEnabled: secondsLeft == 0,
            saturation: BreakFade.saturation(secondsLeft: secondsLeft, total: total),
            voice: BreakFade.voiceAlpha(secondsLeft: secondsLeft, total: total)
        )
    }
}

/// Where the sky's parts stand for a screen of `size` points with `insets` at its edges. On
/// Android the headline and the bubble are measured after they are laid out and the rest follows
/// on the next pass; here the same sizes are worked out first, on the screen's own pixel grid.
struct BreakFrame: Equatable {
    var spot: BreakSprig.Spot
    var compact: Bool
    var skyHeight: Double
    var headlineStyle: KeptTextStyle
    var pleaStyle: KeptTextStyle
    /// The width the plea's words take inside the bubble: their own on one line, or all the
    /// room there is when they wrap.
    var pleaWidth: Double
    /// The headline's and the bubble's heights, cut to whole points as Android cuts them.
    var textHeightDp: Int
    var bubbleHeightDp: Int

    static let headlineBase = DaybreakType.headline.copy(fontSize: 38, lineHeight: 38)
    static let pleaBase = DaybreakType.rowTitle.copy(fontSize: 17, lineHeight: 17 * 1.2)
    static let bubblePadX = 14.0
    static let bubblePadY = 10.0

    static func of(size: CGSize, insets: WindowInsets, fontScale: Double, displayScale: Double) -> BreakFrame {
        let grid = LockPixelGrid(fontScale: fontScale, displayScale: displayScale)
        let width = LockPixelGrid.whole(size.width)
        let height = LockPixelGrid.whole(size.height - insets.statusBars - insets.navigationBars)
        let column = Double(BreakSprig.textWidthDp)
        let headline = fitLongestWord(text: BreakCopy.headline, style: headlineBase, width: column, fontScale: fontScale)
        let textHeight = grid.dp(grid.textPx(BreakCopy.headline, headline, width: column))
        let textBottom = BreakSprig.textTopDp + textHeight
        // The bubble's width does not depend on its own height, so it can be asked for first.
        let bubbleMax = BreakSprig.spot(widthDp: width, heightDp: height, textBottomDp: textBottom, bubbleHeightDp: 0).bubbleMaxWidthDp
        let pleaMax = Double(max(bubbleMax - Int(2 * bubblePadX), 40))
        let plea = fitLongestWord(text: BreakCopy.plea, style: pleaBase, width: pleaMax, fontScale: fontScale)
        let bubbleHeight = grid.dp(grid.textPx(BreakCopy.plea, plea, width: pleaMax) + 2 * grid.px(bubblePadY))
        let spot = BreakSprig.spot(widthDp: width, heightDp: height, textBottomDp: textBottom, bubbleHeightDp: bubbleHeight)
        return BreakFrame(
            spot: spot,
            compact: BreakSprig.compact(height),
            skyHeight: insets.statusBars + Double(spot.crestDp) + Hill.rise,
            headlineStyle: headline,
            pleaStyle: plea,
            pleaWidth: min(plea.measure(text: BreakCopy.plea, width: nil, fontScale: fontScale).width, pleaMax),
            textHeightDp: textHeight,
            bubbleHeightDp: bubbleHeight
        )
    }
}

/// Break the lock in Daybreak (`A4-Break`, `A4-Break-last`, spec Break the lock). An overcast sky
/// with "Break the lock?", Sprig drooping in tears and the bubble "Don't let me wilt."; what the
/// break costs (or the last-resort warning on the fourth break this week); the countdown; and
/// "Never mind, go back" over "Unlock anyway ({s}s)", which becomes "Unlock for {minutes} min".
///
/// The countdown is `secondsLeft`, kept by `LockViewModel` so it survives the page being built
/// again. When `playIntro` is set Sprig rises from behind the hill and the bubble pops, once;
/// `onIntroStarted` tells the view model so a page built again does not replay it. With reduce
/// motion Sprig and the bubble simply appear. Sprig's colour and the bubble's text fade with the
/// countdown either way.
///
/// `sprigMotion` is hoisted for tests, and `frozenAtMs` pins the intro to one moment for a render.
public struct BreakLockScreen: View {
    private let state: LockUi
    private let secondsLeft: Int
    private let onCancel: () -> Void
    private let onConfirm: () -> Void
    private let playIntro: Bool
    private let onIntroStarted: () -> Void
    private let total: Int
    private let sprigMotion: SprigMotion?
    private let frozenAtMs: Int?

    @Environment(\.windowInsets) private var insets
    @Environment(\.keptFontScale) private var fontScale
    @Environment(\.displayScale) private var displayScale
    @Environment(\.localReduceMotion) private var reduce

    /// Decided once: the caller saying the intro has played must not stop the one that is running.
    @State private var decided: Bool?
    @State private var startedAt: Date?
    @State private var over = false

    public init(
        state: LockUi,
        secondsLeft: Int,
        onCancel: @escaping () -> Void,
        onConfirm: @escaping () -> Void,
        playIntro: Bool = false,
        onIntroStarted: @escaping () -> Void = {},
        total: Int = breakCountdownSeconds,
        sprigMotion: SprigMotion? = nil,
        frozenAtMs: Int? = nil
    ) {
        self.state = state
        self.secondsLeft = secondsLeft
        self.onCancel = onCancel
        self.onConfirm = onConfirm
        self.playIntro = playIntro
        self.onIntroStarted = onIntroStarted
        self.total = total
        self.sprigMotion = sprigMotion
        self.frozenAtMs = frozenAtMs
    }

    public var body: some View {
        let face = BreakFace.of(state: state, secondsLeft: secondsLeft, total: total)
        let animateIntro = decided ?? (playIntro && !reduce && frozenAtMs == nil)
        let fade = Animation.linear(duration: Double(fadeMs) / 1000)
        GeometryReader { geometry in
            let frame = BreakFrame.of(size: geometry.size, insets: insets, fontScale: fontScale, displayScale: displayScale)
            let spot = frame.spot
            SkyScaffold(
                sky: Sky.overcast,
                skyHeight: frame.skyHeight,
                skyContent: {
                    // Where the hill's crest is, for tests; takes no space and draws nothing.
                    Color.clear.frame(width: 0, height: 0).offset(y: insets.statusBars + Double(spot.crestDp))
                        .accessibilityIdentifier("break_crest").accessibilityHidden(true)
                    KeptText(BreakCopy.headline, style: frame.headlineStyle, color: D.ink)
                        .accessibilityIdentifier("break_headline")
                        .accessibilityAddTraits(.isHeader)
                        .frame(width: Double(BreakSprig.textWidthDp), alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, insets.statusBars + Double(BreakSprig.textTopDp))
                        .padding(.leading, Double(BreakSprig.textSideDp))
                    // One frame clock for the rise and the pop, stopped once they are over. The
                    // views inside stay the same views throughout, so Sprig's own motion carries on.
                    TimelineView(.animation(paused: !ticking(animateIntro))) { _ in
                        let ms = elapsed(animateIntro)
                        let pop = BreakIntro.pop(ms)
                        ZStack(alignment: .topLeading) {
                            FadingSprig(form: state.sprig.form, motion: sprigMotion, saturation: face.saturation)
                                .animation(fade, value: face.saturation)
                                .accessibilityIdentifier("break_sprig")
                                .frame(width: Double(spot.sprigDp), height: Double(spot.sprigDp))
                                .offset(x: Double(spot.sprigLeftDp), y: insets.statusBars + Double(spot.sprigTopDp) + BreakIntro.riseDp(ms))
                            Bubble(voice: face.voice, fade: fade, frame: frame)
                                .fixedSize()
                                .scaleEffect(pop.scale, anchor: .bottomTrailing)
                                .opacity(pop.alpha)
                                .offset(x: Double(BreakSprig.bubbleLeftDp), y: insets.statusBars + Double(spot.bubbleTopDp))
                        }
                    }
                },
                content: {
                    VStack(alignment: .leading, spacing: 0) {
                        BreakBody(face: face, compact: frame.compact)
                            .clipped()
                            .padding(.top, frame.compact ? -compactLift : 0)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        BreakFooter(face: face, width: geometry.size.width, onCancel: onCancel, onConfirm: onConfirm, compact: frame.compact)
                    }
                }
            )
        }
        .accessibilityIdentifier("break_screen")
        .task {
            guard decided == nil else { return }
            decided = animateIntro
            if playIntro { onIntroStarted() }
            guard animateIntro else { return }
            let start = Date()
            startedAt = start
            // The clock reads the time that has passed; this only marks its end.
            try? await Task.sleep(for: .milliseconds(BreakIntro.endMs))
            if !Task.isCancelled { over = true }
        }
    }

    /// True while the intro is still moving: the sky's contents redraw every frame only then.
    private func ticking(_ animate: Bool) -> Bool { animate && frozenAtMs == nil && startedAt != nil && !over }

    /// Milliseconds into the intro. Without one to play it reads the end at once.
    private func elapsed(_ animate: Bool) -> Int {
        if reduce { return BreakIntro.endMs }
        if let frozenAtMs { return frozenAtMs }
        guard animate, !over else { return BreakIntro.endMs }
        // Before the first frame is on screen the clock stands at the start.
        guard let startedAt else { return 0 }
        return min(BreakIntro.endMs, max(0, Int(Date().timeIntervalSince(startedAt) * 1000)))
    }
}

/// Sprig drooping in tears, its colour an animatable value so each second's fade runs over that second.
private struct FadingSprig: View, Animatable {
    let form: SprigForm
    let motion: SprigMotion?
    var saturation: Double

    nonisolated var animatableData: Double {
        get { saturation }
        set { saturation = newValue }
    }

    var body: some View {
        SprigView(form: form, pose: .droop, tear: true, motion: motion, saturation: saturation)
    }
}

/// "Don't let me wilt.": white, `18 18 4 18` corners (the tail points at Sprig), a soft shadow.
private struct Bubble: View {
    let voice: Double
    let fade: Animation
    let frame: BreakFrame

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18, bottomTrailingRadius: 4, topTrailingRadius: 18, style: .circular)
        KeptText(BreakCopy.plea, style: frame.pleaStyle, color: D.ink)
            .opacity(voice)
            .animation(fade, value: voice)
            .accessibilityIdentifier("break_plea")
            .frame(width: frame.pleaWidth, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, BreakFrame.bubblePadX).padding(.vertical, BreakFrame.bubblePadY)
            // Android's 8dp elevation in the bubble's own shadow colour: next to nothing on the overcast sky.
            .background { shape.fill(D.white).shadow(color: D.bubbleShadow.opacity(0.2), radius: 4, x: 0, y: 2) }
            .accessibilityIdentifier("break_bubble")
    }
}

/// "What it costs" and the countdown. The countdown sits centred in the space left, as the
/// design's `flex: 1`; when there is none (a small screen, a large font) the two scroll together.
struct BreakBody: View {
    let face: BreakFace
    let compact: Bool

    var body: some View {
        GeometryReader { geometry in
            KeptScroll {
                BodyLayout(viewport: geometry.size.height) {
                    BreakCostsList(costs: face.costs, compact: compact)
                    BreakCountdownClock(face: face, width: geometry.size.width - 48, compact: compact)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier("break_body")
        }
    }

    /// The costs at the top; the clock centred in what is left of `viewport`, or right under them
    /// when nothing is left.
    private struct BodyLayout: Layout {
        var viewport: Double

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            guard subviews.count == 2 else { return .zero }
            let width = proposal.width ?? 0
            let top = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
            let clock = subviews[1].sizeThatFits(.unspecified)
            return CGSize(width: width, height: max(viewport, top.height + clock.height))
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            guard subviews.count == 2 else { return }
            let top = subviews[0].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            let clock = subviews[1].sizeThatFits(.unspecified)
            subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: top.height))
            let free = bounds.height - top.height - clock.height
            subviews[1].place(
                at: CGPoint(x: bounds.minX + (bounds.width - clock.width) / 2, y: bounds.minY + top.height + free / 2),
                anchor: .topLeading, proposal: ProposedViewSize(clock)
            )
        }
    }
}

struct BreakCostsList: View {
    let costs: BreakCosts
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 12) {
            KeptText(BreakCopy.costsTitle, style: DaybreakType.section, color: D.ink)
                .accessibilityAddTraits(.isHeader)
            switch costs {
            case let .normal(rows):
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in CostRow(row: row) }
            case let .lastResort(callout, line):
                KeptText(callout, style: DaybreakType.bodySmall.copy(lineHeight: 14 * 1.4), color: D.dangerInk, fontWeight: .semiBold)
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(D.dangerTint, in: RoundedRectangle(cornerRadius: 16, style: .circular))
                    .accessibilityIdentifier("break_last_resort")
                KeptText(line, style: DaybreakType.body.copy(lineHeight: 15 * 1.4), color: D.ink, fontWeight: .semiBold)
                    .accessibilityIdentifier("break_written_off")
            }
        }
        .padding(EdgeInsets(top: 4, leading: 24, bottom: 0, trailing: 24))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("break_costs")
    }
}

private struct CostRow: View {
    let row: BreakCosts.Row

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Circle().fill(tile).frame(width: 40, height: 40)
                .overlay { Icon(icon).frame(width: 24, height: 24) }
            KeptText(row.text, style: DaybreakType.body.copy(lineHeight: 15 * 1.35), color: D.ink, fontWeight: .semiBold)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("break_cost_\(tag)")
    }

    private var icon: ImageVector {
        switch row.kind {
        case .wilt: DaybreakIcons.Wilt
        case .streak: DaybreakIcons.StreakFlame
        case .breaks: DaybreakIcons.Ticket
        }
    }

    private var tile: Color {
        switch row.kind {
        case .wilt: DaybreakIcons.BreakTile.wilt
        case .streak: DaybreakIcons.BreakTile.streak
        case .breaks: DaybreakIcons.BreakTile.breaks
        }
    }

    private var tag: String {
        switch row.kind {
        case .wilt: "wilt"
        case .streak: "streak"
        case .breaks: "breaks"
        }
    }
}

/// "You can unlock in" over the 84pt tabular clock, which steps down rather than clip at large fonts.
struct BreakCountdownClock: View {
    let face: BreakFace
    let width: Double
    let compact: Bool
    @Environment(\.keptFontScale) private var fontScale

    var body: some View {
        let timer = compact ? DaybreakType.timer.copy(fontSize: compactTimerSp, lineHeight: compactTimerSp) : DaybreakType.timer
        VStack(alignment: .center, spacing: 2) {
            KeptText(face.clockLabel, style: DaybreakType.body, color: D.muted, fontWeight: .semiBold, textAlign: .center)
                .accessibilityIdentifier("break_clock_label")
            // Fitted to "0:00", as wide as any clock with tabular figures, so the size never jumps.
            KeptText(face.clock, style: fitLongestWord(text: "0:00", style: timer, width: max(width, 1), fontScale: fontScale), color: D.ink, maxLines: 1)
                .accessibilityIdentifier("break_countdown")
        }
        .padding(.vertical, compact ? 0 : 8)
    }
}

/// "Never mind, go back" over the quiet red "Unlock". `width` is the screen's.
struct BreakFooter: View {
    let face: BreakFace
    let width: Double
    let onCancel: () -> Void
    let onConfirm: () -> Void
    let compact: Bool
    @Environment(\.keptFontScale) private var fontScale

    private static let goBackStyle = DaybreakType.button.copy(fontSize: 18, lineHeight: 23)
    private static let side = 20.0

    var body: some View {
        VStack(spacing: 6) {
            PrimaryButton(text: BreakCopy.goBack, onClick: onCancel, textStyle: Self.goBackStyle, contentPadding: goBackPadding)
                .accessibilityIdentifier("break_go_back")
            LockTextButton(
                text: face.unlock, style: DaybreakType.rowTitle, color: D.danger, enabled: face.unlockEnabled, disabledColor: D.waitingInk,
                minHeight: 52, onClick: onConfirm
            )
            .accessibilityIdentifier("unlock_anyway")
        }
        .padding(EdgeInsets(top: 0, leading: Self.side, bottom: compact ? 16 : 28, trailing: Self.side))
        .navigationBarsPadding()
        .frame(maxWidth: .infinity)
        // The buttons never give way: they take the height they ask for and the page gets the rest.
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The button is at least 60pt tall, 4 more than the shared primary button: the words' own
    /// 8pt above and below grow to make up the difference.
    private var goBackPadding: EdgeInsets {
        let inner = ButtonDefaults.ContentPadding.leading
        let words = Self.goBackStyle.measure(text: BreakCopy.goBack, width: max(width - 2 * Self.side - 2 * inner, 1), fontScale: fontScale).height
        let v = max(8, (60 - words) / 2)
        return EdgeInsets(top: v, leading: inner, bottom: v, trailing: inner)
    }
}
