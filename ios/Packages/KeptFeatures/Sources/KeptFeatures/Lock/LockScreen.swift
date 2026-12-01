// Port of feature/lock/LockScreen.kt.

import CoreText
import KeptCore
import KeptData
import KeptUI
import SwiftUI

/// What the lock screen can ask for. `LockedScreen` owns the rest (the break page, closing).
/// Android's `onPhone` is gone with the Phone button: Phone is never locked on an iPhone.
public struct LockActions {
    public var onComplete: (Int) -> Void
    public var onUndo: (Int) -> Void
    public var onPhoto: (Int, String) -> Void
    public var onBreak: () -> Void
    /// The open face's one button. On Android it opens the app the screen covered; here it is
    /// "Done" and closes the screen.
    public var onOpenApp: () -> Void
    /// "Mark today's {activity} done" on the weekly variant: logs the session and closes the screen if that lifted the lock.
    public var onWeeklyDone: (Int) -> Void
    /// A "This week" row in the habits list: log or undo today's session.
    public var onWeeklyLog: (Int) -> Void
    public var onWeeklyUndo: (Int) -> Void

    public init(
        onComplete: @escaping (Int) -> Void = { _ in },
        onUndo: @escaping (Int) -> Void = { _ in },
        onPhoto: @escaping (Int, String) -> Void = { _, _ in },
        onBreak: @escaping () -> Void = {},
        onOpenApp: @escaping () -> Void = {},
        onWeeklyDone: @escaping (Int) -> Void = { _ in },
        onWeeklyLog: @escaping (Int) -> Void = { _ in },
        onWeeklyUndo: @escaping (Int) -> Void = { _ in }
    ) {
        self.onComplete = onComplete
        self.onUndo = onUndo
        self.onPhoto = onPhoto
        self.onBreak = onBreak
        self.onOpenApp = onOpenApp
        self.onWeeklyDone = onWeeklyDone
        self.onWeeklyLog = onWeeklyLog
        self.onWeeklyUndo = onWeeklyUndo
    }
}

private typealias D = DaybreakColors

/// What the lock screen says and shows for a state, worked out here so the view only draws it
/// and a test can read it. On Android this is the top of the `LockScreen` composable.
struct LockFace: Equatable {
    enum Page: Equatable {
        /// Night lockdown: nothing under the hill but the footer.
        case night
        case weekly(WeeklyLockScreen, goalId: Int)
        case habits
    }

    /// A row of the habits list: a habit, or a weekly goal's session of today.
    struct Row: Equatable, Identifiable {
        var tag: String
        var habitId: Int
        var weekly: Bool
        var title: String
        var detail: String
        var state: HabitRowState
        var photo: Bool

        var id: String { tag }

        /// A tap on a row still to do. A photo habit's tap opens the camera instead, and `saved` follows.
        func tick(_ actions: LockActions) {
            if weekly { actions.onWeeklyLog(habitId) } else { actions.onComplete(habitId) }
        }

        /// Holding a done row.
        func undo(_ actions: LockActions) {
            if weekly { actions.onWeeklyUndo(habitId) } else { actions.onUndo(habitId) }
        }

        /// The camera saved a photo habit's proof at `path`.
        func saved(_ path: String, _ actions: LockActions) { actions.onPhoto(habitId, path) }
    }

    enum Footer: Equatable {
        /// The gold face's one button.
        case open(String)
        /// "Break the lock", alone where Android has it beside "Phone".
        case locked(String)
    }

    var open: Bool
    var headline: String
    var line: String
    /// The weekly variant's headline block: the "Weekly goal" chip, then the two clauses.
    var weekly: Bool
    var pose: SprigPose
    /// What the sky counts. Night lockdown and the weekly variant are not about the day's habits:
    /// they keep the darkest sky of the lock ramp.
    var done: Int
    var total: Int
    var textTopDp: Int
    var page: Page
    /// "1 of 2" beside "Today", or nil with no habits.
    var count: String?
    var rows: [Row]
    var footer: Footer
    /// False on the weekly variant, whose rule is drawn over the gold button above the footer.
    var ruled: Bool

    static func of(_ state: LockUi) -> LockFace {
        let open = state.open
        let night = state.night
        let weekly = state.weekly
        let today = state.lock?.today ?? TodaySummary(habits: [])
        let fixedSky = night || weekly != nil
        let page: Page = if night {
            .night
        } else if let weekly, let goalId = state.weeklyGoal?.id {
            .weekly(weekly, goalId: goalId)
        } else {
            .habits
        }
        let habits = today.habits.map { h in
            Row(
                tag: "lock_habit_\(h.id)", habitId: h.id, weekly: false, title: h.habit.title,
                detail: HomeCopy.habitDetail(target: h.habit.targetValue, unit: h.habit.unit),
                state: !h.isDone ? .toDo : h.late ? .doneLate : .done,
                photo: h.habit.proofType == .photo
            )
        }
        // A must-do session holds the lock with the habits (issue #165): one row each, ticked and
        // undone like a habit.
        let sessions = state.weeklyRows.map { g in
            Row(
                tag: "lock_weekly_row_\(g.id)", habitId: g.id, weekly: true, title: g.goal.title,
                detail: WeeklyLockCopy.rowDetail(WeeklyGoalCopy.target(value: g.goal.targetValue, unit: g.goal.unit)),
                state: g.week.doneToday ? .done : .toDo,
                photo: false
            )
        }
        return LockFace(
            open: open,
            // Where Android names the app it covers, the screen inside KEPT has no one app to name.
            headline: night ? IPhoneCopy.nightHeadline : weekly?.headline ?? (open ? IPhoneCopy.openHeadline : IPhoneCopy.lockedHeadline),
            line: night ? LockCopy.nightLine(state.nightUntilMinute) : weekly?.line ?? LockCopy.line(open),
            weekly: weekly != nil,
            pose: night ? LockCopy.nightPose : LockCopy.pose(open),
            done: fixedSky ? 0 : today.done,
            total: fixedSky ? 0 : today.total,
            textTopDp: weekly != nil ? LockSprig.weeklyTextTopDp : LockSprig.textTopDp,
            page: page,
            count: today.total > 0 ? LockCopy.count(done: today.done, total: today.total) : nil,
            rows: page == .habits ? habits + sessions : [],
            footer: open ? .open(IPhoneCopy.openDone) : .locked(LockCopy.break),
            ruled: { if case .weekly = page { false } else { true } }()
        )
    }

    /// The headline as it is set: the weekly variant keeps each clause whole.
    var shownHeadline: String { weekly ? wholeClauses(headline) : headline }

    static let headlineStyle = DaybreakType.headline.copy(fontSize: 38, lineHeight: 38)
    static let weeklyHeadlineStyle = DaybreakType.headline.copy(fontSize: 36, lineHeight: 37)
    static let lineStyle = DaybreakType.body.copy(lineHeight: 15 * 1.35)
}

/// Where the sky's parts stand for a screen `width` points wide, under a status bar `inset` tall.
/// On Android the headline block is measured after it is laid out and the hill follows on the
/// next pass; here the same sizes are worked out first, on the screen's own pixel grid.
struct LockFrame: Equatable {
    var textWidth: Double
    /// The headline, sized so its longest word (or clause) fits the column.
    var headlineStyle: KeptTextStyle
    /// The headline block's height, cut to whole points as Android cuts it.
    var textHeightDp: Int
    var crestDp: Int
    var skyHeight: Double
    var showSprig: Bool
    var sprigDp: Int
    /// Sprig's top, from the top of the screen.
    var sprigTop: Double
    /// The headline block's top, from the top of the screen.
    var textTop: Double

    static func of(face: LockFace, width: Double, inset: Double, fontScale: Double, displayScale: Double) -> LockFrame {
        // Like compact Home, the column and Sprig widths come from the real screen width.
        let widths = HomeSprig.compactWidths(LockPixelGrid.whole(width))
        let showSprig = !face.weekly || LockSprig.weeklyShowsSprig(fontScale)
        let textWidth = showSprig ? Double(widths.textDp) : width - Double(HomeSprig.textSideDp) * 2
        let base = face.weekly ? LockFace.weeklyHeadlineStyle : LockFace.headlineStyle
        let fitted = fitLongestWord(text: face.shownHeadline, style: base, width: textWidth, fontScale: fontScale)
        let grid = LockPixelGrid(fontScale: fontScale, displayScale: displayScale)
        var heightPx = grid.textPx(face.shownHeadline, fitted, width: textWidth)
            + grid.px(face.weekly ? 10 : 8)
            + grid.textPx(face.line, LockFace.lineStyle, width: textWidth)
        if face.weekly { heightPx += WeeklyChip.heightPx(grid) + grid.px(16) }
        let textHeight = grid.dp(heightPx)
        // A taller block (large font, a long headline) moves the hill down.
        let crest = LockSprig.crestDp(face.textTopDp + textHeight)
        return LockFrame(
            textWidth: textWidth,
            headlineStyle: fitted,
            textHeightDp: textHeight,
            crestDp: crest,
            skyHeight: inset + Double(crest) + Hill.rise,
            showSprig: showSprig,
            sprigDp: widths.sprigDp,
            sprigTop: inset + Double(LockSprig.topDp(crestDp: crest, open: face.open, sprigDp: widths.sprigDp)),
            textTop: inset + Double(face.textTopDp)
        )
    }
}

/// Sizes as Android works them out: in whole pixels, and cut to whole points where the layout
/// rules count in them. On an iPhone, with 2 or 3 pixels to the point, a length in whole points is
/// already on the grid.
struct LockPixelGrid {
    var fontScale: Double
    var displayScale: Double

    /// A length in whole points, cut off as Android's `toInt()` cuts a dp value.
    static func whole(_ points: Double) -> Int { Int((points + 0.001).rounded(.down)) }

    func px(_ points: Double) -> Int { Int((points * displayScale).rounded()) }

    /// Pixels as whole points, cut off.
    func dp(_ px: Int) -> Int { Int(Float(px) / Float(displayScale)) }

    /// The height of `text` in a column `width` wide, in pixels as Android measures it: the font's
    /// ascent and descent, each rounded, and between two lines the line height, rounded up.
    func textPx(_ text: String, _ style: KeptTextStyle, width: Double?) -> Int {
        let font = style.ctFont(fontScale: fontScale)
        let ascent = CTFontGetAscent(font)
        let descent = CTFontGetDescent(font) + CTFontGetLeading(font)
        let lineHeight = style.scaledLineHeight(fontScale: fontScale)
        let height = style.measure(text: text, width: width, fontScale: fontScale).height
        let lines = max(1, Int(((height - ascent - descent) / lineHeight).rounded()) + 1)
        let linePx = Int((lineHeight * displayScale - 0.001).rounded(.up))
        return px(ascent) + px(descent) + (lines - 1) * linePx
    }

    /// The same height in points.
    func textHeight(_ text: String, _ style: KeptTextStyle, width: Double?) -> Double {
        Double(textPx(text, style, width: width)) / displayScale
    }
}

/// The lock screen in Daybreak (`A3-Lock`, spec Lock): the same structure as compact Home. A sky
/// on the lock ramp with the headline left and Sprig guarding on the right, a `#1B1842` hill and
/// ground, the day's habits (tickable right here), and a fixed footer with "Break the lock". Only
/// the habit list scrolls. When the last habit is ticked in time the screen turns gold, Sprig
/// cheers, and the footer becomes one "Done" button.
///
/// While night lockdown holds the phone (`LockUi.night`, issue #164) the same frame shows its night
/// variant: "It's shutdown time." and "Apps open at {end}.", Sprig asleep, "Break the lock", and
/// neither the habit list nor the open state. Finishing habits does not lift it, so the habits
/// stay on Home, where they can still be ticked.
///
/// When a weekly goal's must-do session is the only thing holding the lock (`LockUi.weekly`, issue
/// #165) the frame shows its weekly variant (weekly goals mockup 3): a "Weekly goal" chip,
/// "{remaining} days left, {needed} to go.", the week's strip and today's row, and a gold "Mark
/// today's {activity} done" over "Break the lock". With habits undone as well, the habits list
/// gains a "This week" row for the session instead.
///
/// Android's `appLabel`, the locked app's name, has no counterpart: Apple's shield names the app,
/// and this screen, inside KEPT, says "Your apps can wait." and "Apps are open.".
public struct LockScreen: View {
    private let state: LockUi
    private let actions: LockActions

    @Environment(\.windowInsets) private var insets
    @Environment(\.keptFontScale) private var fontScale
    @Environment(\.displayScale) private var displayScale
    @Environment(\.localReduceMotion) private var reduceMotion

    /// Changes what the face says before it is drawn. Only the render tests pass one, to put
    /// Android's wording in and hold the layout to the Android screenshots.
    private let reword: ((inout LockFace) -> Void)?

    public init(state: LockUi, actions: LockActions) {
        self.state = state
        self.actions = actions
        reword = nil
    }

    init(state: LockUi, actions: LockActions, reword: @escaping (inout LockFace) -> Void) {
        self.state = state
        self.actions = actions
        self.reword = reword
    }

    private var face: LockFace {
        var face = LockFace.of(state)
        reword?(&face)
        return face
    }

    public var body: some View {
        let face = face
        let open = face.open
        let fade = keptTween(reduceMotion: reduceMotion, durationMillis: Motion.skyMs)
        let ink = open ? D.ink : D.skyTextLight
        let soft = open ? D.inkSoft : LockPalette.soft
        let rule = open ? D.line : LockPalette.rule
        GeometryReader { geometry in
            let frame = LockFrame.of(face: face, width: geometry.size.width, inset: insets.statusBars, fontScale: fontScale, displayScale: displayScale)
            SkyScaffold(
                sky: SkyRamp.lockSky(done: face.done, total: face.total),
                skyHeight: frame.skyHeight,
                ground: open ? D.cream : Sky.lockGround,
                lightContent: SkyRamp.lockTextIsLight(done: face.done, total: face.total),
                skyContent: {
                    if frame.showSprig {
                        SprigView(form: state.sprig.form, pose: face.pose, wilted: state.sprig.wilted)
                            .accessibilityIdentifier("lock_sprig")
                            .frame(width: Double(frame.sprigDp), height: Double(frame.sprigDp))
                            .offset(y: frame.sprigTop)
                            .animation(keptTween(reduceMotion: reduceMotion, durationMillis: Motion.riseMs, easing: Motion.RiseEasing), value: frame.sprigTop)
                            .padding(.trailing, Double(HomeSprig.compactSprigEndDp))
                            .frame(maxWidth: .infinity, alignment: .topTrailing)
                    }
                    // Where the hill's crest is, for tests; takes no space and draws nothing.
                    Color.clear.frame(width: 0, height: 0).offset(y: insets.statusBars + Double(frame.crestDp))
                        .accessibilityIdentifier("lock_crest").accessibilityHidden(true)
                    Headline(face: face, frame: frame, ink: ink, soft: soft, fade: fade)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, frame.textTop)
                        .padding(.leading, Double(HomeSprig.textSideDp))
                },
                content: {
                    VStack(alignment: .leading, spacing: 0) {
                        Group {
                            switch face.page {
                            case .night: Color.clear
                            case let .weekly(weekly, goalId): WeeklyPage(w: weekly, rule: rule, onDone: { actions.onWeeklyDone(goalId) })
                            case .habits: HabitsPage(face: face, ink: ink, soft: soft, fade: fade, actions: actions)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        // The weekly variant's rule sits over its gold button, which belongs to the page above.
                        LockFooter(face: face, rule: rule, fade: fade, actions: actions)
                    }
                }
            )
        }
        .accessibilityIdentifier("lock_screen")
    }
}

/// The headline and its line. The weekly variant starts with the "Weekly goal" chip and keeps
/// each clause of its headline whole ("4 days left," / "4 to go.", from the mockup's 36pt): the
/// size steps down until the longer clause fits the column, as it does for a long word.
private struct Headline: View {
    let face: LockFace
    let frame: LockFrame
    let ink: Color
    let soft: Color
    let fade: Animation?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if face.weekly {
                // The chip is not held to the column: at a large font it is wider than the words under it.
                WeeklyChip().fixedSize().frame(width: frame.textWidth, alignment: .leading)
                Color.clear.frame(height: 16)
            }
            KeptText(face.shownHeadline, style: frame.headlineStyle, color: ink)
                .animation(fade, value: face.open)
                .accessibilityIdentifier("lock_headline")
                .accessibilityAddTraits(.isHeader)
            Color.clear.frame(height: face.weekly ? 10 : 8)
            KeptText(face.line, style: LockFace.lineStyle, color: soft)
                .animation(fade, value: face.open)
                .accessibilityIdentifier("lock_line")
        }
        .frame(width: frame.textWidth, alignment: .leading)
    }
}

/// The least height the habit list keeps: about two rows.
private let listMin = 128.0

/// "Today" and the habits. The list keeps at least `listMin` of height: on a small screen at a
/// large font, where the sky and the footer would squeeze it to nothing, "Today" and the list
/// scroll together instead, and the list keeps scrolling inside. The footer never scrolls.
private struct HabitsPage: View {
    let face: LockFace
    let ink: Color
    let soft: Color
    let fade: Animation?
    let actions: LockActions

    var body: some View {
        GeometryReader { geometry in
            KeptScroll {
                RestLayout(viewport: geometry.size.height, least: listMin, rest: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        KeptText("Today", style: DaybreakType.section, color: ink)
                            .animation(fade, value: face.open)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        if let count = face.count {
                            KeptText(count, style: DaybreakType.bodySmall, color: soft, fontWeight: .semiBold, maxLines: 1)
                                .animation(fade, value: face.open)
                                .accessibilityIdentifier("lock_count")
                        }
                    }
                    .padding(EdgeInsets(top: 2, leading: 24, bottom: 10, trailing: 24))
                    KeptScroll {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(face.rows) { row in LockHabitRow(row: row, open: face.open, actions: actions) }
                        }
                        .padding(EdgeInsets(top: 0, leading: 20, bottom: 12, trailing: 20))
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .accessibilityIdentifier("lock_habit_list")
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// Two children one over the other, measured as the Android pages measure them: one takes the
/// height it asks for, and the child at `rest` takes what is left of `viewport`, but never less
/// than `least`. When that makes the pair taller than the viewport, the scroll view around them
/// scrolls.
struct RestLayout: Layout {
    var viewport: Double
    var least: Double
    /// Which child takes the rest: 1 on the habits page (the list, under "Today"), 0 on the weekly
    /// page (the week, over the gold button).
    var rest: Int

    private func heights(_ width: Double?, _ subviews: Subviews) -> (first: Double, second: Double) {
        guard subviews.count == 2 else { return (0, 0) }
        let fixed = Double(subviews[1 - rest].sizeThatFits(ProposedViewSize(width: width.map { CGFloat($0) }, height: nil)).height)
        let remaining = max(viewport - fixed, least)
        return rest == 1 ? (fixed, remaining) : (remaining, fixed)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.map { Double($0) }
        let h = heights(width, subviews)
        return CGSize(width: width ?? 0, height: h.first + h.second)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let h = heights(Double(bounds.width), subviews)
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: h.first))
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + h.first), anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: h.second))
    }
}

/// A habit on the lock screen: the dark row while locked, the cream page's row once open. A tick
/// goes through the same actions as Home's; a photo habit opens the camera from the lock screen
/// and saves the proof the same way (`View.photoTick`).
private struct LockHabitRow: View {
    let row: LockFace.Row
    let open: Bool
    let actions: LockActions
    @State private var snapping = false

    var body: some View {
        DaybreakHabitRow(
            title: row.title,
            detail: row.detail,
            state: row.state,
            onTick: { if row.photo { snapping = true } else { row.tick(actions) } },
            onUndo: { row.undo(actions) },
            photo: row.photo,
            night: !open
        )
        .accessibilityIdentifier(row.tag)
        .photoTick(isPresented: $snapping) { path in row.saved(path, actions) }
    }
}

/// Locked: "Break the lock", in the right half of the row, where Android has it beside "Phone".
/// Open: one "Done" button. `face.ruled` is false on the weekly variant, whose rule is drawn over
/// the gold button above this row (`WeeklyPage`).
struct LockFooter: View {
    let face: LockFace
    let rule: Color
    let fade: Animation?
    let actions: LockActions

    private static let gap = 12.0

    var body: some View {
        VStack(spacing: 0) {
            if face.ruled { Rectangle().fill(rule).animation(fade, value: face.open).frame(height: 1.5) }
            Group {
                switch face.footer {
                case let .open(text):
                    PrimaryButton(text: text, onClick: actions.onOpenApp, textStyle: DaybreakType.button.copy(fontSize: 18, lineHeight: 23))
                        .accessibilityIdentifier("lock_open_app")
                case let .locked(text):
                    HStack(alignment: .center, spacing: Self.gap) {
                        Color.clear.frame(maxWidth: .infinity).frame(height: 0)
                        LockTextButton(
                            text: text, style: DaybreakType.rowTitle.copy(fontWeight: .semiBold), color: LockPalette.soft, minHeight: 56,
                            onClick: actions.onBreak
                        )
                        .accessibilityIdentifier("break_lock")
                    }
                }
            }
            .padding(EdgeInsets(top: 12, leading: 20, bottom: 28, trailing: 20))
            .navigationBarsPadding()
        }
        .frame(maxWidth: .infinity)
        // The footer never gives way: it takes the height it asks for and the page gets the rest.
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A Material text button: words only, fully round under the finger, as wide as the room it is
/// given and at least `minHeight` tall.
struct LockTextButton: View {
    let text: String
    let style: KeptTextStyle
    let color: Color
    var enabled = true
    var disabledColor: Color?
    let minHeight: Double
    let onClick: () -> Void

    var body: some View {
        let ink = enabled ? color : disabledColor ?? color
        Button(action: onClick) {
            KeptText(text, style: style, color: ink, textAlign: .center)
                .padding(ButtonDefaults.TextButtonContentPadding)
                .frame(maxWidth: .infinity, minHeight: minHeight)
        }
        .buttonStyle(Pressed(color: ink))
        .disabled(!enabled)
    }

    /// What a press looks like where Android draws a ripple: the text's colour at 10% over the button.
    private struct Pressed: ButtonStyle {
        let color: Color

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .background(Capsule(style: .circular).fill(color.opacity(configuration.isPressed ? 0.1 : 0)))
                .contentShape(Rectangle())
        }
    }
}
