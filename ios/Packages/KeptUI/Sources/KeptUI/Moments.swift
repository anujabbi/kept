// Port of core/ui/Moments.kt.

import CoreText
import KeptCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// `.pop`: `cubic-bezier(.3, 1.6, .5, 1)`.
private let popEasing = CubicBezierEasing(0.3, 1.6, 0.5, 1)

/// `.ring`: CSS `ease-out`.
private let ringEasing = CubicBezierEasing(0, 0, 0.58, 1)

/// `#5C4A1A`, "Tap to carry on" on the gold moment (`A16-Celebrate`).
private let tapInk = Color(argb: 0xFF5C_4A1A)

/// The clock of one moment (`MomentMotion`). It runs once, from the first time the moment is on
/// screen, when `playIntro` is set and reduce motion is off, and tells `onIntroStarted` so a
/// screen that is built again shows the end state instead of playing it again. Otherwise it reads
/// the end at once. `frozenAtMs` pins it to one frame, for render tests.
///
/// A view gets one from `MomentClockReader` and hands it to `MomentPetals` and `MomentSprig`,
/// which redraw every frame while it runs.
public struct MomentClock {
    public let playing: Bool
    public let elapsed: () -> Int

    /// True while `elapsed` is still counting: the views that read it redraw every frame only then.
    let ticking: Bool

    init(playing: Bool, ticking: Bool = false, elapsed: @escaping () -> Int) {
        self.playing = playing
        self.ticking = ticking
        self.elapsed = elapsed
    }
}

/// Android's `rememberMomentClock(playIntro, onIntroStarted, frozenAtMs)`: holds the clock of the
/// moment drawn inside it and hands it to `content`.
///
///     MomentClockReader(playIntro: playIntro, onIntroStarted: onIntroStarted, frozenAtMs: frozenAtMs) { clock in
///         MomentPetals(clock: clock)
///     }
public struct MomentClockReader<Content: View>: View {
    private let playIntro: Bool
    private let onIntroStarted: () -> Void
    private let frozenAtMs: Int?
    private let content: (MomentClock) -> Content

    @Environment(\.localReduceMotion) private var reduce
    /// Decided once: the caller saying the intro has played must not stop the one that is running.
    @State private var decided: Bool?
    @State private var startedAt: Date?
    @State private var over = false

    public init(playIntro: Bool, onIntroStarted: @escaping () -> Void, frozenAtMs: Int? = nil, @ViewBuilder content: @escaping (MomentClock) -> Content) {
        self.playIntro = playIntro
        self.onIntroStarted = onIntroStarted
        self.frozenAtMs = frozenAtMs
        self.content = content
    }

    public var body: some View {
        let play = decided ?? (playIntro && !reduce && frozenAtMs == nil)
        content(clock(play: play))
            .task {
                if decided == nil { decided = play }
                guard play, !over else { return }
                let start = startedAt ?? Date()
                if startedAt == nil {
                    startedAt = start
                    onIntroStarted()
                }
                // The clock reads the time that has passed, so a moment that was off screen for a
                // while comes back where it would have been; this only marks its end.
                let left = Double(MomentMotion.endMs) / 1000 - Date().timeIntervalSince(start)
                if left > 0 { try? await Task.sleep(for: .seconds(left)) }
                if !Task.isCancelled { over = true }
            }
    }

    private func clock(play: Bool) -> MomentClock {
        let end = MomentMotion.endMs
        if reduce { return MomentClock(playing: false) { end } }
        if let frozenAtMs { return MomentClock(playing: true) { frozenAtMs } }
        guard play else { return MomentClock(playing: false) { end } }
        if over { return MomentClock(playing: true) { end } }
        // Before the first frame is on screen the clock stands at the start.
        guard let startedAt else { return MomentClock(playing: true) { 0 } }
        return MomentClock(playing: true, ticking: true) { min(end, max(0, Int(Date().timeIntervalSince(startedAt) * 1000))) }
    }
}

/// The 18 petals of a moment, while they are falling. It fills the room it is given.
public struct MomentPetals: View {
    private let clock: MomentClock

    public init(clock: MomentClock) { self.clock = clock }

    public var body: some View {
        let falling = clock.playing && clock.elapsed() < MomentMotion.shower.endMs
        if falling {
            TimelineView(.animation(paused: !clock.ticking)) { _ in
                let ms = clock.elapsed()
                Petals(shower: MomentMotion.shower, elapsed: { ms })
            }
            .accessibilityIdentifier("moment_petals")
        }
    }
}

/// Sprig cheering in a moment (`.pop` box): it pops up from below, and a ring behind it grows and
/// fades. `sizeDp` is the box; the ring and the optional `glow` are placed in the design's
/// proportions of the design box `designDp`. With reduce motion Sprig is simply there, without the
/// ring (which ends invisible).
public struct MomentSprig: View {
    private let form: SprigForm
    private let sizeDp: Int
    private let designDp: Int
    private let ringDp: Int
    private let ringColor: Color
    private let clock: MomentClock
    private let glow: Color?

    @Environment(\.displayScale) private var displayScale

    public init(form: SprigForm, sizeDp: Int, designDp: Int, ringDp: Int, ringColor: Color, clock: MomentClock, glow: Color? = nil) {
        self.form = form
        self.sizeDp = sizeDp
        self.designDp = designDp
        self.ringDp = ringDp
        self.ringColor = ringColor
        self.clock = clock
        self.glow = glow
    }

    public var body: some View {
        // A whole number of pixels, as Android sizes a box.
        let side = (Double(sizeDp) * displayScale).rounded() / displayScale
        let k = Double(sizeDp) / Double(designDp)
        // One frame clock for the pop and the ring, stopped when the moment is over. The views
        // inside stay the same views throughout, so Sprig's own motion carries on unbroken.
        TimelineView(.animation(paused: !clock.ticking)) { _ in
            let ms = clock.elapsed()
            let p = MomentMotion.pop(popEasing.transform(MomentMotion.popProgress(ms)))
            SprigView(form: form, pose: .cheer)
                .accessibilityIdentifier("moment_sprig")
                .frame(width: side, height: side)
                .background { behind(ms: ms, side: side) }
                // Faded as one picture, not Sprig and the glow each on their own.
                .compositingGroup()
                .opacity(p.alpha)
                .scaleEffect(p.scale)
                .offset(y: p.yDp * k)
        }
        .frame(width: side, height: side)
        .accessibilityIdentifier("moment_pop")
    }

    /// The glow and the ring. The ring grows past the box and a canvas draws nothing outside
    /// itself, so this canvas is as big as the ring gets, centred on the box.
    private func behind(ms: Int, side: Double) -> some View {
        let unit = side / Double(designDp)
        let ring = Double(ringDp)
        let reach = max(side, ring * unit * MomentMotion.ringToScale) + 2
        let inset = (reach - side) / 2
        let playing = clock.playing
        let ringColor = ringColor
        let glow = glow
        return Canvas { context, _ in
            var context = context
            context.translateBy(x: inset, y: inset)
            if let glow {
                // `left: 40px; right: 40px; bottom: 6px; height: 26px; border-radius: 50%`.
                let oval = CGRect(x: 40 * unit, y: side - (6 + 26) * unit, width: side - 80 * unit, height: 26 * unit)
                context.fill(Path(ellipseIn: oval), with: .color(glow))
            }
            let e = ringEasing.transform(MomentMotion.ringProgress(ms))
            let alpha = MomentMotion.ringAlpha(e)
            if playing && alpha > 0 {
                let stroke = 6 * unit
                // A CSS border sits inside the box: the stroke's centre is half a border in.
                let r = (ring * unit / 2 - stroke / 2) * MomentMotion.ringScale(e)
                let circle = CGRect(x: side / 2 - r, y: side / 2 - r, width: 2 * r, height: 2 * r)
                context.stroke(Path(ellipseIn: circle), with: .color(ringColor.opacity(alpha)), lineWidth: stroke * MomentMotion.ringScale(e))
            }
        }
        .frame(width: reach, height: reach)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// Calls `onTap` for a tap anywhere inside, Sprig included: the moment listens alongside its
    /// children, so Sprig still hops under the finger but the tap carries on all the same.
    public func tapAnywhere(_ onTap: @escaping () -> Void) -> some View {
        contentShape(Rectangle()).simultaneousGesture(TapGesture().onEnded(onTap))
    }
}

/// The full-screen "Promise kept" moment (`A16-Celebrate`, spec Moments): gold, Sprig cheering in
/// `form`'s outfit at 260pt with its pop and fading ring, 18 petals, "Promise kept.", "Day {n} of
/// your streak. Apps are open." and "Tap to carry on". A tap anywhere calls `onCarryOn`. KEPT
/// shows it over the app and the lock screen shows it before its gold open state (issue #130).
///
/// VoiceOver hears it as one button that reads the headline, the line and "Tap to carry on", and
/// while it is up nothing behind it can be reached.
public struct PromiseKeptMoment: View {
    private let form: SprigForm
    private let streakDays: Int
    private let onCarryOn: () -> Void
    private let playIntro: Bool
    private let onIntroStarted: () -> Void
    private let frozenAtMs: Int?

    @Environment(\.windowInsets) private var insets
    @Environment(\.keptFontScale) private var fontScale
    @Environment(\.displayScale) private var displayScale

    public init(
        form: SprigForm,
        streakDays: Int,
        onCarryOn: @escaping () -> Void,
        playIntro: Bool = true,
        onIntroStarted: @escaping () -> Void = {},
        frozenAtMs: Int? = nil
    ) {
        self.form = form
        self.streakDays = streakDays
        self.onCarryOn = onCarryOn
        self.playIntro = playIntro
        self.onIntroStarted = onIntroStarted
        self.frozenAtMs = frozenAtMs
    }

    public var body: some View {
        let day = CelebrationCopy.streakDay(streakDays)
        // The buzz goes with the intro: when it plays, and not for a frame pinned by a test.
        MomentClockReader(playIntro: playIntro, onIntroStarted: { celebrateBuzz(); onIntroStarted() }, frozenAtMs: frozenAtMs) { clock in
            GeometryReader { geometry in
                page(clock: clock, line: CelebrationCopy.line(day), width: whole(geometry.size.width), height: whole(geometry.size.height))
            }
            .background(Sky.gold)
            .statusBarIcons(light: false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(CelebrationCopy.spoken(day))
            .accessibilityAddTraits([.isButton, .isModal])
            .accessibilityAction { onCarryOn() }
            .accessibilityIdentifier("celebration")
            .tapAnywhere(onCarryOn)
        }
    }

    private func page(clock: MomentClock, line: String, width: Int, height: Int) -> some View {
        let top = whole(insets.statusBars)
        let bottom = whole(insets.navigationBars)
        let fitted = fitLongestWord(text: CelebrationCopy.headline, style: headlineStyle, width: Double(width - 56), fontScale: fontScale)
        // The words: the headline, 6pt, the line.
        let textPx = heightPx(CelebrationCopy.headline, fitted, width: width - 56) + px(6) + heightPx(line, lineStyle, width: width - 56)
        let tapPx = heightPx(CelebrationCopy.carryOn, tapStyle, width: width - 56)
        // "Tap to carry on" sits 40pt above the bottom; the centred block never runs into it.
        let tapReserve = 40 + dp(tapPx) + 12
        let text = dp(textPx)
        let sprig = MomentFit.sprigDp(designDp: MomentFit.celebrateDp, heightDp: height, restDp: top + bottom + tapReserve + 6 + text, widthDp: width - 56)
        let block = sprig + 6 + text
        let ideal = (height - block) / 2
        let lowest = height - bottom - tapReserve - block
        let y = max(min(ideal, lowest), top)
        let total = max(height, y + block + tapReserve + bottom)

        return ZStack(alignment: .top) {
            MomentPetals(clock: clock)
            KeptScroll {
                ZStack(alignment: .top) {
                    VStack(spacing: 0) {
                        MomentSprig(form: form, sizeDp: sprig, designDp: MomentFit.celebrateDp, ringDp: 200, ringColor: DaybreakColors.white.opacity(0.7), clock: clock)
                        Color.clear.frame(height: snap(6))
                        KeptText(CelebrationCopy.headline, style: fitted, color: DaybreakColors.ink, textAlign: .center)
                            .accessibilityIdentifier("celebration_headline")
                        Color.clear.frame(height: snap(6))
                        KeptText(line, style: lineStyle, color: DaybreakColors.inkSoft, textAlign: .center)
                            .accessibilityIdentifier("celebration_line")
                    }
                    .padding(.horizontal, 28)
                    .padding(.top, snap(y))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    KeptText(CelebrationCopy.carryOn, style: tapStyle, color: tapInk, textAlign: .center)
                        .accessibilityIdentifier("celebration_carry_on")
                        .padding(EdgeInsets(top: 0, leading: 28, bottom: snap(bottom + 40), trailing: 28))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
                .frame(height: snap(total))
            }
            // The page moves only when it is taller than the screen, as on Android.
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
    }

    /// A length in whole points, cut off as Android's `toInt()` cuts a dp value.
    private func whole(_ points: Double) -> Int { Int((points + 0.001).rounded(.down)) }

    // Android measures in whole pixels, and the layout above counts the whole points that hold a
    // text's pixels. The same is done here on this screen's own pixel grid, so the moment is laid
    // out as on an Android screen of the same density. With 2 or 3 pixels to the point, as on an
    // iPhone, `snap` changes nothing.

    private func px(_ points: Double) -> Int { Int((points * displayScale).rounded()) }

    private func dp(_ px: Int) -> Int { Int((Double(px) / displayScale - 0.001).rounded(.up)) }

    /// A layout length on the pixel grid.
    private func snap(_ points: Int) -> Double { Double(px(Double(points))) / displayScale }

    /// The height of `text` in a column `width` wide, in pixels as Android measures it: the font's
    /// ascent and descent, each rounded, and between two lines the line height, rounded up.
    private func heightPx(_ text: String, _ style: KeptTextStyle, width: Int) -> Int {
        let paragraph = TextParagraph(
            spans: [AnnotatedString.Span(text)], style: style, fontScale: fontScale, textAlign: .center, textDecoration: nil,
            softWrap: true, maxLines: nil, overflow: .clip
        )
        let lines = paragraph.frame(width: Double(width)).lines.count
        let font = style.ctFont(fontScale: fontScale)
        let linePx = Int((style.scaledLineHeight(fontScale: fontScale) * displayScale - 0.001).rounded(.up))
        return px(CTFontGetAscent(font)) + px(CTFontGetDescent(font) + CTFontGetLeading(font)) + (lines - 1) * linePx
    }
}

/// `font-size: 52px; line-height: 1; font-weight: 800; letter-spacing: -0.03em`.
private let headlineStyle = DaybreakType.display.copy(lineHeight: 52)

/// `font-size: 18px; font-weight: 600` (line height 1.4, as body copy).
private let lineStyle = DaybreakType.body.copy(fontSize: 18, lineHeight: 18 * 1.4, fontWeight: .semiBold)

/// `font-size: 14px; font-weight: 700`.
private let tapStyle = DaybreakType.body.copy(fontSize: 14, lineHeight: 19, fontWeight: .bold)

/// The moment's short double buzz (kept from issue #9): Android's 18ms and 34ms buzzes 60ms
/// apart are two light taps on an iPhone, the second 78ms after the first. A Mac does nothing.
@MainActor
private func celebrateBuzz() {
    #if canImport(UIKit)
    let generator = UIImpactFeedbackGenerator(style: .light)
    generator.impactOccurred()
    Task {
        try? await Task.sleep(for: .milliseconds(78))
        generator.impactOccurred()
    }
    #endif
}
