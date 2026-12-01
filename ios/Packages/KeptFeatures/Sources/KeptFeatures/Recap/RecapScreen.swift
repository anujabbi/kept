// Port of feature/recap/RecapScreen.kt.

import KeptCore
import KeptData
import KeptUI
import SwiftUI

public struct RecapUi: Equatable, Sendable {
    public var record: DayRecordEntity?
    public var date: LocalDate
    /// Derived from this day and the one before it, see `RecapRules.streakReset` (issue #16).
    public var streakReset: Bool

    public init(record: DayRecordEntity? = nil, date: LocalDate = TimeSource.system.today(), streakReset: Bool = false) {
        self.record = record
        self.date = date
        self.streakReset = streakReset
    }

    public var outcome: RecapOutcome? { record.map(RecapRules.outcome) }

    /// Weekly goals whose missed must-do session explains the day (story #176); usually none.
    public var weeklyMissed: [String] { record.map(RecapRules.weeklyMissed) ?? [] }
}

/// The recap of one closed day. `date` is the day's key (`2026-11-20`), as the route carries it on
/// Android. A key that is not a date shows "Nothing recorded."; Android stops with an error there.
@MainActor @Observable
public final class RecapViewModel {
    public private(set) var state: RecapUi

    @ObservationIgnored private let deps: Dependencies
    @ObservationIgnored private let date: LocalDate?
    /// Android keeps this in the saved state (`recap_intro_played`), so a rotation does not replay
    /// the moment. The view model here lives exactly as long as the screen is shown. Not observed:
    /// the page that started the moment must not be drawn again for having started it.
    @ObservationIgnored private var introPlayed = false

    public init(deps: Dependencies, date: String) {
        self.deps = deps
        self.date = LocalDate.parse(date)
        state = RecapUi(date: self.date ?? deps.time.today())
    }

    /// Follows the day's record and the one before it until cancelled.
    public func run() async {
        guard let date else { return }
        for await (r, previous) in combineLatest(deps.days.observe(date), deps.days.observe(date.minusDays(1))) {
            state = RecapUi(record: r, date: date, streakReset: RecapRules.streakReset(record: r, previous: previous))
        }
    }

    /// The kept-day petals and bar grow play once per showing.
    public var introPending: Bool { !introPlayed }

    public func introStarted() {
        introPlayed = true
    }
}

public struct RecapScreen: View {
    private let deps: Dependencies
    private let onClose: () -> Void
    private let onOpenSprigs: () -> Void
    @State private var vm: RecapViewModel
    @State private var shared: ShareCard.Item?

    public init(deps: Dependencies, date: String, onClose: @escaping () -> Void, onOpenSprigs: @escaping () -> Void) {
        self.deps = deps
        self.onClose = onClose
        self.onOpenSprigs = onOpenSprigs
        _vm = State(initialValue: RecapViewModel(deps: deps, date: date))
    }

    public var body: some View {
        RecapContent(
            s: vm.state, onClose: onClose, onOpenSprigs: onOpenSprigs,
            playIntro: vm.introPending, onIntroStarted: vm.introStarted,
            onShare: { shared = deps.shareCard($0) }
        )
        .task { await vm.run() }
        .shareSheet(item: $shared)
    }
}

private typealias D = DaybreakColors

/// `.grow`: `cubic-bezier(.3, 1.3, .5, 1)`.
private let GrowEasing = CubicBezierEasing(0.3, 1.3, 0.5, 1)

/// `.knob`: `cubic-bezier(.3, 1.8, .5, 1)`.
private let PopEasing = CubicBezierEasing(0.3, 1.8, 0.5, 1)

/// The next form's silhouette (`filter: brightness(0) opacity(0.22)`).
private let silhouetteAlpha = 0.22

func recapSky(_ o: RecapOutcome?) -> Color {
    switch o {
    case .kept: Sky.gold
    case .shield: Sky.tide
    case .lockOff: Sky.recapLockOff
    case .tooLate: Sky.recapTooLate
    case .slipped, .writtenOff, nil: Sky.overcast
    }
}

/// Every word and number the recap shows for a state, named by the tag of the text that shows it.
/// The views below are handed these and draw nothing else.
struct RecapWords: Equatable, Sendable {
    var headline: String
    /// Nil when nothing was recorded.
    var line: String?
    var done: String?
    var doneLabel: String?
    var broken: String?
    var brokenLabel: String?
    /// "{Next} in {n} days" and "Day {d} of {target}", or nil at the final form.
    var next: String?
    var count: String?
    /// "Sprig is {Form}, the final form.", or nil below it.
    var final: String?
    /// The first button, or nil when there is only "Done".
    var second: String?
    var doneButton: String

    var all: [String] { [headline, line, done, doneLabel, broken, brokenLabel, next, count, final, second, doneButton].compactMap { $0 } }
}

/// When the kept-day moment plays and how far into it the page is.
struct RecapMoment: Equatable, Sendable {
    /// The value of `kept` the decision below was made for.
    private(set) var decidedFor: Bool?
    private(set) var play = false
    var startedAt: Date?
    var over = false

    /// Android's `remember(kept) { playIntro && kept && !reduce }`: decided once the record has
    /// loaded. A later change (the view model now saying the intro has played) must not cancel
    /// the moment that is running.
    func plays(kept: Bool, playIntro: Bool, reduce: Bool) -> Bool {
        decidedFor == kept ? play : playIntro && kept && !reduce
    }

    mutating func decide(kept: Bool, playIntro: Bool, reduce: Bool) {
        guard decidedFor != kept else { return }
        play = playIntro && kept && !reduce
        decidedFor = kept
        startedAt = nil
        over = false
    }

    /// Milliseconds into the moment at `now`: 0 until it starts, `RecapMotion.endMs` once it is
    /// over or when it does not play at all.
    func elapsed(play: Bool, now: Date) -> Int {
        guard play, !over else { return RecapMotion.endMs }
        guard let startedAt else { return 0 }
        return min(max(Int(now.timeIntervalSince(startedAt) * 1000), 0), RecapMotion.endMs)
    }
}

/// What drives the moment: the screen's own clock, or a fixed instant so a test can draw one frame.
enum RecapClock: Equatable, Sendable {
    case live
    case frozen(ms: Int)
}

/// The numbers one layout of the recap came out with, in points from the top left of the page.
/// Tests read them where the Android tests read the bounds of tagged nodes.
struct RecapMetrics: Equatable, Sendable {
    var width = 0.0
    var height = 0.0
    var inset = 0.0
    var compact = false
    /// The headline block: its top, how wide and tall it is, and its bottom as the layout rounds it.
    var textTop = 0.0
    var textWidth = 0.0
    var textHeight = 0.0
    var textBottom = 0.0
    /// The headline's style once its longest word fits.
    var headlineStyle = DaybreakType.display
    /// The width each stat's value and label get.
    var statWidth = 0.0
    var crest = 0.0
    var sprigLeft = 0.0
    var sprigTop = 0.0
    var sprigSize = 0.0
    var skyHeight = 0.0
    /// The stats and the card, as measured.
    var bodyHeight = 0.0
    /// One footer button, and the footer with its margins.
    var buttonHeight = 0.0
    var buttonWidth = 0.0
    var footerHeight = 0.0
    /// The whole page; over `height` it scrolls.
    var total = 0.0

    var scrollRange: Double { total - height }
    var sprigBottom: Double { sprigTop + sprigSize }
    var sprigRight: Double { sprigLeft + sprigSize }
    var statsTop: Double { skyHeight }
    var cardBottom: Double { skyHeight + bodyHeight }
    var buttonTop: Double { total - footerHeight }
}

/// Collects the metrics of the layouts drawn inside it (see `EnvironmentValues.recapMetrics`).
@MainActor
final class RecapMetricsRecorder {
    var last: RecapMetrics?
}

extension EnvironmentValues {
    /// Set by tests to learn how the recap laid itself out.
    @Entry var recapMetrics: RecapMetricsRecorder? = nil
}

/// The recap in Daybreak (`A5-Recap*`, spec Recap), without the view model so render tests can
/// draw it. A 400pt sky in the outcome's colour with the headline, the line and Sprig in the
/// outcome's pose; two stats; the progress card toward the next form; and the two buttons.
///
/// On a kept day, when `playIntro` is set and reduce motion is off, 14 petals fall once, the bar
/// grows from yesterday to today and the knob pops; `onIntroStarted` tells the view model so a
/// recreated screen does not replay it. The page scrolls only when it cannot fit (a small screen
/// or a large font).
///
/// `onShare` stands in for the Android `Context`: "Share this look" hands it the card to share.
public struct RecapContent: View {
    private let s: RecapUi
    private let onClose: () -> Void
    private let onOpenSprigs: () -> Void
    private let playIntro: Bool
    private let onIntroStarted: () -> Void
    private let sprigMotion: SprigMotion?
    private let onShare: (ShareCard.Content) -> Void
    private let clock: RecapClock

    @Environment(\.localReduceMotion) private var reduce
    @Environment(\.windowInsets) private var insets
    @Environment(\.displayScale) private var displayScale
    @Environment(\.keptFontScale) private var fontScale
    @Environment(\.recapMetrics) private var recorder
    @State private var moment = RecapMoment()

    public init(
        s: RecapUi,
        onClose: @escaping () -> Void,
        onOpenSprigs: @escaping () -> Void = {},
        playIntro: Bool = false,
        onIntroStarted: @escaping () -> Void = {},
        sprigMotion: SprigMotion? = nil,
        onShare: @escaping (ShareCard.Content) -> Void = { _ in }
    ) {
        self.init(
            s: s, onClose: onClose, onOpenSprigs: onOpenSprigs, playIntro: playIntro, onIntroStarted: onIntroStarted,
            sprigMotion: sprigMotion, onShare: onShare, clock: .live
        )
    }

    init(
        s: RecapUi,
        onClose: @escaping () -> Void,
        onOpenSprigs: @escaping () -> Void = {},
        playIntro: Bool = false,
        onIntroStarted: @escaping () -> Void = {},
        sprigMotion: SprigMotion? = nil,
        onShare: @escaping (ShareCard.Content) -> Void = { _ in },
        clock: RecapClock
    ) {
        self.s = s
        self.onClose = onClose
        self.onOpenSprigs = onOpenSprigs
        self.playIntro = playIntro
        self.onIntroStarted = onIntroStarted
        self.sprigMotion = sprigMotion
        self.onShare = onShare
        self.clock = clock
    }

    private var r: DayRecordEntity? { s.record }
    var outcome: RecapOutcome? { s.outcome }
    var kept: Bool { outcome == .kept }
    var streak: Int { r?.streakEnd ?? 0 }
    var progress: RecapProgress { RecapProgress.of(streak: streak, grows: kept) }
    var form: SprigForm { SprigForm.forStreak(streak) }
    var pose: SprigPose { outcome.map(RecapCopy.pose) ?? .idle }

    var words: RecapWords {
        var words = RecapWords(
            headline: outcome.map(RecapCopy.headline) ?? RecapCopy.nothing,
            line: outcome.map { RecapCopy.line(o: $0, streak: streak, reset: s.streakReset, weeklyMissed: s.weeklyMissed) },
            doneButton: RecapCopy.done
        )
        guard let r else { return words }
        words.done = RecapCopy.done(done: r.habitsDone, total: r.habitsTotal)
        words.doneLabel = RecapCopy.habitsDone
        words.broken = "\(r.breaksUsed)"
        words.brokenLabel = RecapCopy.brokenLabel(r.breaksUsed)
        switch progress {
        case .final(let form):
            words.final = RecapCopy.finalForm(form)
        case .toward(let toward):
            words.next = RecapCopy.nextLine(next: toward.to, daysLeft: toward.daysLeft)
            words.count = RecapCopy.dayCount(day: toward.day, target: toward.target)
        }
        words.second = kept ? RecapCopy.share : RecapCopy.seeSprigs
        return words
    }

    /// What "Share this look" shares, on a kept day.
    var shareContent: ShareCard.Content? {
        guard kept, let r else { return nil }
        return ShareCard.Content(
            spec: SprigSpec(form: form, pose: .cheer),
            headline: "Day \(r.streakEnd) kept",
            subline: "\(r.habitsDone) of \(r.habitsTotal) habits"
        )
    }

    /// The first button: share the look on a kept day, otherwise open the Sprig tab.
    func onSecond() {
        if let shareContent { onShare(shareContent) } else { onOpenSprigs() }
    }

    /// "Done".
    func onDone() { onClose() }

    /// The style of the line under the headline.
    static let lineStyle = Headline.lineStyle

    /// The two stats' values in the size that fits the wider one, so the labels start on one line.
    static func statStyle(done: String, broken: String, cellWidth: Double, fontScale: Double) -> KeptTextStyle {
        let base = DaybreakType.display.copy(fontSize: 28, lineHeight: 28 * 1.1, letterSpacing: .em(-0.02))
        return fitLongestWord(text: done.utf16.count >= broken.utf16.count ? done : broken, style: base, width: cellWidth - 8, fontScale: fontScale)
    }

    private enum Part: Hashable, Sendable {
        case headline, line, stats, card, secondLabel, doneLabel
    }

    public var body: some View {
        let words = words
        let kept = kept
        let play = moment.plays(kept: kept, playIntro: playIntro, reduce: reduce)
        let inset = insets.statusBars
        GeometryReader { geometry in
            let maxWidth = Double(geometry.size.width)
            let maxHeight = Double(geometry.size.height)
            let width = Int(maxWidth)
            let room = Int(maxHeight - inset)
            let compact = RecapSprig.compact(room)
            let textWidth = Double(width - 2 * RecapSprig.textSideDp)
            let cellWidth = Double((width - 48) / 2)
            let buttonWidth = words.second == nil ? maxWidth - 2 * footerSide : (maxWidth - 2 * footerSide - footerGap) / 2
            let labelWidth = max(buttonWidth - buttonPadding.leading - buttonPadding.trailing, 0)
            let headlineStyle = Headline.style(text: words.headline, kept: kept, width: textWidth, fontScale: fontScale)
            MeasuringHeights {
                KeptText(words.headline, style: headlineStyle).frame(width: textWidth, alignment: .leading).measuredHeight(Part.headline)
                if let line = words.line {
                    KeptText(line.unbrokenAtHyphens, style: Headline.lineStyle).frame(width: textWidth, alignment: .leading).measuredHeight(Part.line)
                }
                if r != nil {
                    Stats(words: words, cellWidth: cellWidth).frame(width: maxWidth).measuredHeight(Part.stats)
                    ProgressCard(progress: progress, words: words, kept: kept, elapsed: RecapMotion.endMs)
                        .frame(width: maxWidth)
                        .measuredHeight(Part.card)
                }
                if let second = words.second {
                    KeptText(second, style: DaybreakType.button, textAlign: .center).frame(width: labelWidth).measuredHeight(Part.secondLabel)
                }
                KeptText(words.doneButton, style: DaybreakType.button, textAlign: .center).frame(width: labelWidth).measuredHeight(Part.doneLabel)
            } content: { (heights: [Part: Double]) in
                // Heights in whole pixels, then back to points rounded up (`grid.dp`), so the page
                // asks for at least the room it needs and never scrolls by a pixel.
                let grid = PixelGrid(displayScale)
                let textPx = grid.textPx(height: heights[.headline] ?? 0, style: headlineStyle, fontScale: fontScale)
                    + (words.line == nil ? 0 : grid.px(Headline.lineGap) + grid.textPx(height: heights[.line] ?? 0, style: Headline.lineStyle, fontScale: fontScale))
                // Each part and the space between them in whole pixels, as Android adds them up.
                let cardGap = Double(compact ? RecapSprig.compactCardGapDp : 24)
                let bodyPx = r == nil ? 0 : grid.px(heights[.stats] ?? 0) + grid.px(cardGap) + grid.px(heights[.card] ?? 0)
                let labels = [heights[.secondLabel], heights[.doneLabel]].compactMap { $0 }
                // Both buttons are as tall as the taller one (`fillMaxHeight` in an intrinsic row).
                let buttonHeight = max(buttonMin, (labels.max() ?? 0) + buttonPadding.top + buttonPadding.bottom)
                let footerBottom = Double(compact ? RecapSprig.compactFooterDp : 28)
                let footerPx = grid.px(insets.navigationBars) + grid.px(footerBottom) + grid.px(buttonHeight)
                let below = Int(Hill.rise) + grid.dp(bodyPx) + RecapSprig.minGapDp + grid.dp(footerPx)
                let spot = RecapSprig.spot(
                    widthDp: width, heightDp: room, textBottomDp: RecapSprig.textTopDp + grid.dp(textPx), belowCrestDp: below, kept: kept
                )
                let skyHeight = inset + Double(spot.crestDp) + Hill.rise
                let total = max(maxHeight, skyHeight + Double(grid.dp(bodyPx + footerPx)) + Double(RecapSprig.minGapDp))
                let _ = record(RecapMetrics(
                    width: maxWidth, height: maxHeight, inset: inset, compact: compact,
                    textTop: inset + Double(RecapSprig.textTopDp), textWidth: textWidth,
                    textHeight: (heights[.headline] ?? 0) + (words.line == nil ? 0 : Headline.lineGap + (heights[.line] ?? 0)),
                    textBottom: inset + Double(RecapSprig.textTopDp + grid.dp(textPx)), headlineStyle: headlineStyle,
                    statWidth: (maxWidth - 48) / 2 - 8,
                    crest: inset + Double(spot.crestDp), sprigLeft: Double(spot.sprigLeftDp), sprigTop: inset + Double(spot.sprigTopDp),
                    sprigSize: Double(spot.sprigDp), skyHeight: skyHeight, bodyHeight: Double(bodyPx) / grid.scale, buttonHeight: buttonHeight,
                    buttonWidth: buttonWidth, footerHeight: insets.navigationBars + footerBottom + buttonHeight, total: total
                ))
                KeptScroll {
                    SkyScaffold(
                        sky: recapSky(outcome),
                        skyHeight: skyHeight,
                        skyContent: {
                            // Where the hill's crest is, for tests; draws nothing. One point, not none: a UI test
                            // cannot read where an element of no size is.
                            Color.clear.frame(width: 1, height: 1).offset(y: inset + Double(spot.crestDp)).accessibilityIdentifier("recap_crest")
                            Headline(text: words.headline, style: headlineStyle, line: words.line, width: textWidth)
                                .padding(.top, inset + Double(RecapSprig.textTopDp))
                                .padding(.leading, Double(RecapSprig.textSideDp))
                            SprigView(form: form, pose: pose, motion: sprigMotion)
                                .frame(width: Double(spot.sprigDp), height: Double(spot.sprigDp))
                                .offset(x: Double(spot.sprigLeftDp), y: inset + Double(spot.sprigTopDp))
                                .accessibilityIdentifier("recap_sprig")
                            clocked(play) { ms in
                                if play, ms < RecapMotion.petalsEndMs {
                                    Petals(shower: RecapMotion.shower, elapsed: { ms }).accessibilityIdentifier("recap_petals")
                                }
                            }
                        },
                        content: {
                            clocked(play) { ms in page(words: words, cellWidth: cellWidth, cardGap: grid.snapped(cardGap), elapsed: ms) }
                            Color.clear.frame(height: Double(RecapSprig.minGapDp))
                            Spacer(minLength: 0)
                            Footer(
                                secondLabel: words.second,
                                secondHeight: heights[.secondLabel] ?? 0,
                                doneHeight: heights[.doneLabel] ?? 0,
                                height: buttonHeight,
                                onSecond: onSecond,
                                onDone: onDone,
                                bottom: footerBottom
                            )
                        }
                    )
                    .frame(height: total)
                    .containerIdentifier("recap_page")
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
        }
        .containerIdentifier("recap_screen")
        // Android's `LaunchedEffect(play)`: the moment starts when it is decided, once.
        .task(id: play) {
            moment.decide(kept: kept, playIntro: playIntro, reduce: reduce)
            guard play, clock == .live else { return }
            guard moment.startedAt == nil else {
                moment.over = true
                return
            }
            onIntroStarted()
            moment.startedAt = Date()
            try? await Task.sleep(for: .milliseconds(RecapMotion.endMs))
            if !Task.isCancelled { moment.over = true }
        }
    }

    private func record(_ metrics: RecapMetrics) {
        recorder?.last = metrics
    }

    /// The stats and the progress card: everything between the hill and the buttons.
    @ViewBuilder
    private func page(words: RecapWords, cellWidth: Double, cardGap: Double, elapsed: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if r != nil {
                Stats(words: words, cellWidth: cellWidth)
                ProgressCard(progress: progress, words: words, kept: kept, elapsed: elapsed).padding(.top, cardGap)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    /// `content` at the moment's current millisecond: redrawn every frame while the moment plays,
    /// drawn once at its end state otherwise.
    @ViewBuilder
    private func clocked<V: View>(_ play: Bool, @ViewBuilder content: @escaping (Int) -> V) -> some View {
        switch clock {
        case .frozen(let ms):
            content(play ? ms : RecapMotion.endMs)
        case .live:
            if play, !moment.over {
                let moment = moment
                TimelineView(.animation) { timeline in content(moment.elapsed(play: true, now: timeline.date)) }
            } else {
                content(RecapMotion.endMs)
            }
        }
    }
}

/// The headline (52sp kept, 40sp otherwise, never split inside a word) and the line under it.
private struct Headline: View {
    let text: String
    let style: KeptTextStyle
    let line: String?
    let width: Double

    static let lineStyle = DaybreakType.body.copy(fontSize: 18, lineHeight: 18 * 1.35, fontWeight: .semiBold)
    static let lineGap = 10.0

    static func style(text: String, kept: Bool, width: Double, fontScale: Double) -> KeptTextStyle {
        let size = Double(RecapSprig.headlineSp(kept))
        let base = DaybreakType.display.copy(fontSize: size, lineHeight: size * 0.98, letterSpacing: .em(-0.03))
        return fitLongestWord(text: text, style: base, width: width, fontScale: fontScale)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            KeptText(text, style: style, color: D.ink).accessibilityIdentifier("recap_headline")
            if let line {
                KeptText(line.unbrokenAtHyphens, style: Self.lineStyle, color: D.inkSoft)
                    .padding(.top, Self.lineGap)
                    .accessibilityIdentifier("recap_line")
            }
        }
        .frame(width: width, alignment: .leading)
    }
}

/// "{done} of {total}" habits done | "{n}" lock(s) broken. The values never wrap; they step down.
private struct Stats: View {
    let words: RecapWords
    let cellWidth: Double
    @Environment(\.keptFontScale) private var fontScale

    var body: some View {
        let done = words.done ?? ""
        let broken = words.broken ?? ""
        let style = RecapContent.statStyle(done: done, broken: broken, cellWidth: cellWidth, fontScale: fontScale)
        HStack(alignment: .top, spacing: 0) {
            Stat(value: done, label: words.doneLabel ?? "", tag: "recap_done", valueStyle: style)
            Stat(value: broken, label: words.brokenLabel ?? "", tag: "recap_broken", valueStyle: style)
                .background(alignment: .leading) { Rectangle().fill(D.rowLine).frame(width: 1.5) }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .containerIdentifier("recap_stats")
    }
}

private struct Stat: View {
    let value: String
    let label: String
    let tag: String
    let valueStyle: KeptTextStyle

    var body: some View {
        // 4pt sides so a long label at a large font wraps before it touches the divider.
        VStack(alignment: .center, spacing: 2) {
            KeptText(value, style: valueStyle, color: D.ink, textAlign: .center, maxLines: 1).accessibilityIdentifier(tag)
            KeptText(label, style: DaybreakType.caption.copy(fontWeight: .semiBold), color: D.muted, textAlign: .center)
                .accessibilityIdentifier("\(tag)_label")
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
    }
}

/// The progress card (`A5-Recap`): "{Next} in {n} days" and "Day {d} of {target}" over the current
/// form, the bar and the next form's silhouette; at the final form, one line and no bar.
private struct ProgressCard: View {
    let progress: RecapProgress
    let words: RecapWords
    let kept: Bool
    let elapsed: Int
    @Environment(\.keptFontScale) private var fontScale
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let lineStyle = DaybreakType.rowTitle.copy(fontSize: 17, lineHeight: 22, fontWeight: .extraBold)
        VStack(alignment: .leading, spacing: 14) {
            switch progress {
            case .final(let form):
                HStack(alignment: .center, spacing: 10) {
                    MiniSprig(form: form, silhouette: false, tag: "recap_from_sprig")
                    KeptText(words.final ?? "", style: lineStyle, color: D.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("recap_final")
                }
            case .toward(let toward):
                let countStyle = DaybreakType.bodySmall.copy(fontWeight: .semiBold)
                CardHeader {
                    KeptText(words.next ?? "", style: lineStyle, color: D.ink)
                        .layoutValue(key: InkWidth.self, value: lineStyle.width(text: words.next ?? "", fontScale: fontScale))
                        .accessibilityIdentifier("recap_next")
                    KeptText(words.count ?? "", style: countStyle, color: D.muted)
                        .layoutValue(key: InkWidth.self, value: countStyle.width(text: words.count ?? "", fontScale: fontScale))
                        .accessibilityIdentifier("recap_count")
                }
                HStack(alignment: .center, spacing: 10) {
                    MiniSprig(form: toward.from, silhouette: false, tag: "recap_from_sprig")
                    Bar(p: toward, kept: kept, elapsed: elapsed)
                    MiniSprig(form: toward.to, silhouette: true, tag: "recap_to_sprig")
                }
            }
        }
        .padding(EdgeInsets(top: 16, leading: 16, bottom: 18, trailing: 16))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(D.purplePale, in: RoundedRectangle(cornerRadius: 24, style: .circular))
        .containerIdentifier("recap_progress")
        .padding(.horizontal, PixelGrid(displayScale).snapped(20))
    }
}

/// How wide a text's letters are on one line. A `KeptText` box is a whole number of points wide,
/// up to a point more than its letters, which shows when the text is set against a right edge.
private struct InkWidth: LayoutValueKey {
    static let defaultValue: Double? = nil
}

/// The card's top line (`justify-content: space-between; align-items: baseline`): the first view at
/// the start and the second at the end on a shared baseline when both fit with `gap` between them;
/// otherwise the second goes under the first, at the start. A flow row with space between left
/// them touching when they only just fit (QA on #129).
private struct CardHeader: Layout {
    /// Least space between "{Next} in {n} days" and "Day {d} of {target}" on one line.
    static let gap = 12.0
    static let between = 2.0

    private struct Plan {
        var size = CGSize.zero
        var first = CGPoint.zero
        var second = CGPoint.zero
        var loose = ProposedViewSize.unspecified
    }

    private func plan(width: Double?, subviews: Subviews) -> Plan {
        guard subviews.count == 2 else { return Plan() }
        let loose = ProposedViewSize(width: width.map { CGFloat($0) }, height: nil)
        let a = subviews[0].dimensions(in: loose)
        let b = subviews[1].dimensions(in: loose)
        // A text that wrapped is as wide as its box; one on a single line as wide as its letters.
        let widthA = min(subviews[0][InkWidth.self] ?? .infinity, Double(a.width))
        let widthB = min(subviews[1][InkWidth.self] ?? .infinity, Double(b.width))
        let w = width ?? widthA + Self.gap + widthB
        if widthA + Self.gap + widthB <= w {
            let baseA = Double(a[VerticalAlignment.firstTextBaseline])
            let baseB = Double(b[VerticalAlignment.firstTextBaseline])
            let base = max(baseA, baseB)
            let h = max(base - baseA + Double(a.height), base - baseB + Double(b.height))
            return Plan(size: CGSize(width: w, height: h), first: CGPoint(x: 0, y: base - baseA), second: CGPoint(x: w - widthB, y: base - baseB), loose: loose)
        }
        return Plan(
            size: CGSize(width: w, height: Double(a.height) + Self.between + Double(b.height)),
            first: .zero, second: CGPoint(x: 0, y: Double(a.height) + Self.between), loose: loose
        )
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        plan(width: proposal.width.flatMap { $0.isFinite ? Double($0) : nil }, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let plan = plan(width: Double(bounds.width), subviews: subviews)
        subviews[0].place(at: CGPoint(x: bounds.minX + plan.first.x, y: bounds.minY + plan.first.y), anchor: .topLeading, proposal: plan.loose)
        subviews[1].place(at: CGPoint(x: bounds.minX + plan.second.x, y: bounds.minY + plan.second.y), anchor: .topLeading, proposal: plan.loose)
    }
}

/// A 48pt Sprig, drawn still, over its form's name; the next form is a silhouette in its outfit.
private struct MiniSprig: View {
    let form: SprigForm
    let silhouette: Bool
    let tag: String

    var body: some View {
        VStack(alignment: .center, spacing: 2) {
            SprigView(form: form, pose: .idle, silhouetteAlpha: silhouette ? silhouetteAlpha : nil, animate: false)
                .frame(width: 48, height: 48)
                .accessibilityIdentifier(tag)
            KeptText(form.displayName, style: DaybreakType.smallLabel, color: silhouette ? D.muted : D.ink, textAlign: .center, maxLines: 1)
        }
    }
}

/// The bar's measures, in whole pixels as Android lays it out.
enum RecapBar {
    static let height = 16.0
    static let fillMin = 16.0
    static let knob = 26.0
    static let knobRing = 4.0
    /// The knob's right edge runs 6pt past the fill's (`right: -6px`), its top 5pt above the bar.
    static let knobPast = 6.0
    static let knobAbove = 5.0

    /// How much of the bar is filled `elapsed` milliseconds into the moment: today's share, or on
    /// a kept day the share growing from yesterday's.
    static func fraction(p: RecapProgress.Toward, kept: Bool, elapsed: Int) -> Double {
        if !kept { return p.toFraction }
        return p.fromFraction + (p.toFraction - p.fromFraction) * GrowEasing.transform(RecapMotion.growProgress(elapsed))
    }

    /// The fill's width in pixels for a bar `widthPx` wide: never under the 16pt minimum, never over the bar.
    static func fillPx(widthPx: Int, fraction: Double, grid: PixelGrid) -> Int {
        // Single precision, as Android multiplies it, so the cut to whole pixels matches.
        min(max(grid.px(fillMin), Int(Float(widthPx) * Float(fraction))), widthPx)
    }

    static func knobScale(elapsed: Int) -> Double {
        RecapMotion.knobScale(t: RecapMotion.popProgress(elapsed), ease: PopEasing.transform)
    }
}

/// The bar: a 16pt `#DCD6FA` track, the purple fill (at least 16pt), a dot for each day inside the
/// span (white once behind, faint purple ahead) and the white knob on today.
private struct Bar: View {
    let p: RecapProgress.Toward
    let kept: Bool
    let elapsed: Int
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let grid = PixelGrid(displayScale)
        let p = p
        GeometryReader { geometry in
            let w = Double(geometry.size.width)
            let fillW = Double(RecapBar.fillPx(widthPx: grid.px(w), fraction: RecapBar.fraction(p: p, kept: kept, elapsed: elapsed), grid: grid)) / grid.scale
            let k = grid.snapped(RecapBar.knob)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8, style: .circular).fill(D.purple)
                    .frame(width: fillW, height: RecapBar.height)
                    .accessibilityIdentifier("recap_bar_fill")
                Canvas { context, size in
                    for d in p.dots {
                        let centre = CGPoint(x: size.width * d.fraction, y: size.height / 2)
                        context.fill(
                            Path(ellipseIn: CGRect(x: centre.x - 3, y: centre.y - 3, width: 6, height: 6)),
                            with: .color(d.reached ? D.white.opacity(0.55) : D.purple.opacity(0.25))
                        )
                    }
                }
                .frame(width: w, height: RecapBar.height)
                Circle().fill(D.white)
                    .padding(grid.snapped(RecapBar.knobRing))
                    .frame(width: k, height: k)
                    .background(D.purple, in: Circle())
                    .scaleEffect(RecapBar.knobScale(elapsed: elapsed))
                    .offset(x: fillW + grid.snapped(RecapBar.knobPast) - k, y: -grid.snapped(RecapBar.knobAbove))
                    .accessibilityIdentifier("recap_knob")
            }
        }
        .frame(height: RecapBar.height)
        .background(D.purpleTrack, in: RoundedRectangle(cornerRadius: 8, style: .circular))
        // Decoration, as on Android, where the bar has no semantics: VoiceOver reads the two
        // lines above it.
        .accessibilityHidden(true)
        .accessibilityIdentifier("recap_bar")
    }
}

/// Two buttons share a 360pt screen at 154pt each; the standard 24pt sides would wrap "Share this
/// look" onto two lines, so the label gets 10pt sides instead (the button is still 56pt tall).
private let buttonPadding = EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10)
private let buttonMin = 56.0
private let footerSide = 20.0
private let footerGap = 12.0

/// "Share this look" or "See my Sprigs", and "Done", side by side (`A5-Recap`).
///
/// Both are `height` tall, as an intrinsic-height row makes them on Android. A button here cannot
/// be stretched from outside, so each gets the padding that brings its own label (`secondHeight`,
/// `doneHeight`) to that height.
private struct Footer: View {
    let secondLabel: String?
    let secondHeight: Double
    let doneHeight: Double
    let height: Double
    let onSecond: () -> Void
    let onDone: () -> Void
    let bottom: Double
    @Environment(\.displayScale) private var displayScale

    private func padding(_ label: Double) -> EdgeInsets {
        let side = max((height - label) / 2, buttonPadding.top)
        return EdgeInsets(top: side, leading: buttonPadding.leading, bottom: side, trailing: buttonPadding.trailing)
    }

    var body: some View {
        let grid = PixelGrid(displayScale)
        HStack(alignment: .top, spacing: grid.snapped(footerGap)) {
            if let secondLabel {
                SecondaryButton(text: secondLabel, onClick: onSecond, contentPadding: padding(secondHeight))
                    .accessibilityIdentifier("recap_second")
            }
            PrimaryButton(text: RecapCopy.done, onClick: onDone, contentPadding: padding(doneHeight))
                .accessibilityIdentifier("recap_done_button")
        }
        .padding(EdgeInsets(top: 0, leading: grid.snapped(footerSide), bottom: grid.snapped(bottom), trailing: grid.snapped(footerSide)))
        .navigationBarsPadding()
    }
}
