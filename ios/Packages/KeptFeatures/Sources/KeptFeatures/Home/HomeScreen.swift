// Port of feature/home/HomeScreen.kt.

import KeptCore
import KeptData
import KeptUI
import SwiftUI

private typealias D = DaybreakColors

/// What Home can ask for. Navigation is the caller's; Sprig is not a way to navigate.
struct HomeActions {
    var onComplete: (Int) -> Void = { _ in }
    var onUndo: (Int) -> Void = { _ in }
    var onPhoto: (Int, String) -> Void = { _, _ in }
    var onOpenPermissions: () -> Void = {}
    var onOpenHabits: () -> Void = {}
    var onFirstLandingSeen: () -> Void = {}
    /// Logs today's session of a weekly goal; a second call the same day stores nothing.
    var onWeeklyDone: (Int) -> Void = { _ in }
    var onWeeklyUndo: (Int) -> Void = { _ in }
    var onAddWeeklyGoal: () -> Void = {}
    /// iPhone only: opens the in-app Locked screen, from the "Apps are locked" banner.
    var onOpenLocked: () -> Void = {}
}

public struct HomeScreen: View {
    private let onOpenRecap: (String) -> Void
    private let onOpenReveal: (Int) -> Void
    private let onOpenPermissions: () -> Void
    private let onOpenHabits: () -> Void
    private let onAddWeeklyGoal: () -> Void
    private let onOpenLocked: () -> Void

    @State private var vm: HomeViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.homeInFront) private var inFront

    /// `onOpenLocked` is iPhone only: the banner Home shows while a lock holds opens the in-app
    /// Locked screen through it.
    public init(
        deps: Dependencies,
        onOpenRecap: @escaping (String) -> Void,
        onOpenReveal: @escaping (Int) -> Void,
        onOpenPermissions: @escaping () -> Void,
        onOpenHabits: @escaping () -> Void,
        onAddWeeklyGoal: @escaping () -> Void,
        onOpenLocked: @escaping () -> Void
    ) {
        self.onOpenRecap = onOpenRecap
        self.onOpenReveal = onOpenReveal
        self.onOpenPermissions = onOpenPermissions
        self.onOpenHabits = onOpenHabits
        self.onAddWeeklyGoal = onAddWeeklyGoal
        self.onOpenLocked = onOpenLocked
        _vm = State(initialValue: HomeViewModel(deps: deps))
    }

    public var body: some View {
        let s = vm.state
        Group {
            if s.loaded {
                HomeContent(
                    s: s,
                    actions: HomeActions(
                        onComplete: { vm.complete($0) },
                        onUndo: { vm.undo($0) },
                        onPhoto: { id, path in vm.completeWithPhoto(habitId: id, path: path) },
                        onOpenPermissions: leaving(onOpenPermissions),
                        onOpenHabits: leaving(onOpenHabits),
                        onFirstLandingSeen: { vm.firstLandingSeen() },
                        onWeeklyDone: { vm.logWeekly($0) },
                        onWeeklyUndo: { vm.undoWeekly($0) },
                        onAddWeeklyGoal: leaving(onAddWeeklyGoal),
                        onOpenLocked: leaving(onOpenLocked)
                    )
                )
            } else {
                Color.clear
            }
        }
        .task { await vm.run() }
        // Surface a fresh evolution first, then a pending recap.
        .onChange(of: s.unseenUnlock?.id, initial: true) { _, id in
            if let id {
                vm.firstLandingSeen()
                onOpenReveal(id)
            }
        }
        .onChange(of: RecapCue(pending: s.pendingRecapDate, unseen: s.unseenUnlock?.id, inFront: inFront), initial: true) { _, cue in
            if cue.inFront && cue.pending != nil && cue.unseen == nil {
                vm.openPendingRecap { date in
                    vm.firstLandingSeen()
                    onOpenRecap(date)
                }
            }
        }
        // The first-landing banner lasts while Home stays on screen. Leaving Home, by navigating
        // away or the app going to the background, ends it (issue #41). Coming back to the front,
        // the permissions may have changed in Settings.
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: vm.refreshPermissions()
            case .background: vm.firstLandingSeen()
            default: break
            }
        }
        .onDisappear { vm.firstLandingSeen() }
    }

    /// A way out of Home: it ends the first-landing banner however the caller shows the next
    /// screen, as leaving Home does on Android.
    private func leaving(_ open: @escaping () -> Void) -> () -> Void {
        {
            vm.firstLandingSeen()
            open()
        }
    }

    /// What the recap waits on: a pending date, no evolution to show first, and Home in front.
    ///
    /// Home goes on following the store under a page pushed over it, where Android's effects stop
    /// with the screen. Under the evolution screen it hears that the unlock was seen, and taking
    /// the recap then would take it with nowhere to open: the shell opens it from Home only, so
    /// it would never be shown. It is taken when Home is next in front.
    private struct RecapCue: Equatable {
        var pending: String?
        var unseen: Int?
        var inFront: Bool
    }
}

extension EnvironmentValues {
    /// False while another page covers Home in its tab. The shell sets it; alone, Home is in front.
    @Entry var homeInFront: Bool = true

    /// How far Home's page is scrolled when it is drawn to an image, which cannot scroll: the
    /// render tests set it where an Android screenshot was taken scrolled.
    @Entry var homeRenderScroll: Double = 0
}

// MARK: - What Home shows, worked out from its state

extension HomeUiState {
    var headline: String { HomeCopy.headline(total: day.total, done: day.done, keptOnTime: day.keptOnTime) }

    /// The line under the headline.
    var line: String {
        let giveUp = (lock?.settings ?? KeptData.Settings()).dueMinute.minuteOfDayLabel()
        return HomeCopy.line(
            total: day.total, done: day.done, giveUp: giveUp, pastDue: pastDue,
            breakActive: lock?.breakActiveUntil != nil, weeklyMissed: day.weeklyMissed
        )
    }

    /// Only a day finished before the give-up time is worth cheering about (issue #7), and not
    /// while a weekly goal's must-do session is still holding the lock (story #175).
    var sprigPose: SprigPose { SprigLook.pose(wilted: sprig.wilted, allDone: day.keptOnTime) }

    /// The week row, oldest first. Today is gold once the whole promise is kept: the habits and,
    /// on a must-do day, the session (story #176).
    var weekDots: [(LocalDate, DayDot)] {
        lastSeven.map { ($0.0, dayDot(isToday: $0.0 == date, record: $0.1, todayKept: day.keptOnTime)) }
    }
}

/// A banner above "Today".
enum HomeBanner: Equatable {
    /// iPhone only: a lock holds, and the banner opens the in-app Locked screen.
    case locked
    /// A permission the lock needs is missing; `body` names it.
    case lockOff(body: String)
    case firstLanding(body: String)
    case tooLate
}

func showTooLate(_ s: HomeUiState) -> Bool { s.pastDue && s.today.total > 0 && !s.today.allDoneOnTime }

/// Banners, in the spec's order, when they apply. On iPhone "Apps are locked" comes first, and
/// not together with "Lock is off": a lock that cannot be enforced has no screen to open.
func homeBanners(_ s: HomeUiState) -> [HomeBanner] {
    var out: [HomeBanner] = []
    if s.lockActive && s.missingLockPermissions.isEmpty { out.append(.locked) }
    if !s.missingLockPermissions.isEmpty { out.append(.lockOff(body: RequiredPermissions.lockOffBody(s.missingLockPermissions))) }
    if s.firstLanding { out.append(.firstLanding(body: s.notificationsGranted ? firstLandingBody : firstLandingBodyNoNotifications)) }
    if showTooLate(s) { out.append(.tooLate) }
    return out
}

/// What a habit's row on Home shows.
struct HomeHabit: Equatable {
    var id: Int
    var title: String
    var detail: String
    var state: HabitRowState
    var photo: Bool

    static func of(_ h: HabitToday) -> HomeHabit {
        HomeHabit(
            id: h.id,
            title: h.habit.title,
            detail: HomeCopy.habitDetail(target: h.habit.targetValue, unit: h.habit.unit),
            state: !h.isDone ? .toDo : h.late ? .doneLate : .done,
            photo: h.habit.proofType == .photo
        )
    }
}

// MARK: - The screen

/// Home in Daybreak (spec, Home; #218): a compact sky that follows the progress ramp, the headline
/// on the left and Sprig rising over the hill on the right, then one scrolling page: banners, the
/// habits, the week's goals, the last seven days and the shield. Rows are roomy for 1 to 3 habits
/// and compact from 4 (`HomeLayout`).
struct HomeContent: View {
    let s: HomeUiState
    let actions: HomeActions

    @State private var shieldOpen: Bool
    @Environment(\.windowInsets) private var insets
    @Environment(\.keptFontScale) private var fontScale
    @Environment(\.displayScale) private var displayScale
    @Environment(\.localReduceMotion) private var reduceMotion

    /// `shieldOpen` is how the shield's card starts out; a render test draws it open.
    init(s: HomeUiState, actions: HomeActions, shieldOpen: Bool = false) {
        self.s = s
        self.actions = actions
        _shieldOpen = State(initialValue: shieldOpen)
    }

    var body: some View {
        GeometryReader { geometry in
            content(width: geometry.size.width)
        }
    }

    private func content(width: Double) -> some View {
        // The sky and Sprig follow the habits and any must-do session still holding.
        let total = s.day.total
        let done = s.day.done
        let light = SkyRamp.homeTextIsLight(done: done, total: total)
        let grid = PixelGrid(scale: displayScale, fontScale: fontScale)
        let inset = insets.statusBars
        // Column and Sprig widths come from the real screen width, not the 390pt design.
        let widths = HomeSprig.homeWidths(Int((width + 0.001).rounded(.down)))
        let headline = HomeWords(s: s, textWidth: Double(widths.textDp), fontScale: fontScale)
        // The headline block's height; a taller block (large font) moves the hill down.
        let textBottom = textTop + grid.wholeDp(headline.heightPx(grid))
        let crest = HomeSprig.homeCrestDp(textBottom)
        let skyHeight = inset + Double(crest) + Hill.rise
        let sprigTop = inset + Double(HomeSprig.homeTopDp(crestDp: crest, done: done, total: total))

        return ZStack(alignment: .topLeading) {
            SkyScaffold(
                sky: SkyRamp.homeSky(done: done, total: total),
                skyHeight: skyHeight,
                lightContent: light,
                skyContent: {
                    // Tapping hops (SprigView handles it); it opens nothing.
                    SprigView(form: s.form, pose: s.sprigPose, wilted: s.sprig.wilted)
                        .frame(width: Double(widths.sprigDp), height: Double(widths.sprigDp))
                        .testTag("home_sprig")
                        .offset(y: sprigTop)
                        .animation(keptTween(reduceMotion: reduceMotion, durationMillis: Motion.riseMs, easing: Motion.RiseEasing), value: sprigTop)
                        .padding(.trailing, Double(HomeSprig.compactSprigEndDp))
                        .frame(maxWidth: .infinity, alignment: .topTrailing)
                    // Where the hill's crest is, for tests; takes no space and draws nothing.
                    Color.clear.frame(width: 0, height: 0).testTag("home_crest").padding(.top, inset + Double(crest))
                    SkyInk(ink: SkyRamp.textOn(light).resolve(in: EnvironmentValues())) { ink in
                        HeadlineBlock(words: headline, streakDays: s.sprig.streakDays, ink: ink, grid: grid)
                            // Only the colour eases; a headline that changes its lines does so at once.
                            .transaction { $0.animation = nil }
                    }
                    .animation(keptTween(reduceMotion: reduceMotion, durationMillis: Motion.skyMs), value: light)
                    .padding(.top, inset + Double(textTop))
                },
                content: {
                    // The page starts 24pt above the sky's bottom edge, so the first row sits about
                    // 28pt under the crest, clear of the hill's curve at the sides.
                    HomePage(s: s, actions: actions, shieldOpen: shieldOpen, onToggleShield: { shieldOpen.toggle() }, width: width)
                        .padding(.top, -pageLift)
                }
            )
            if shieldOpen {
                // Tapping anywhere, the button included, closes the card. Hidden from VoiceOver,
                // which closes it with the button.
                Color.clear.contentShape(Rectangle())
                    .onTapGesture { shieldOpen = false }
                    .accessibilityHidden(true)
                    .testTag("home_shield_scrim")
            }
        }
    }
}

private let textTop = 16

/// The page is drawn this much higher and taller than its slot under the sky.
private let pageLift = 24.0

/// Hands its content the sky's text colour, eased when it changes inside an animation.
private struct SkyInk<Content: View>: View, Animatable {
    var ink: Color.Resolved
    @ViewBuilder let content: (Color) -> Content

    nonisolated var animatableData: Color.Resolved.AnimatableData {
        get { ink.animatableData }
        set { ink.animatableData = newValue }
    }

    var body: some View { content(Color(ink)) }
}

/// Home's headline and the line under it, in the styles they are set in. The block's height,
/// which decides where the hill's crest is, comes from these before anything is laid out.
struct HomeWords {
    let headline: String
    let line: String
    let headStyle: KeptTextStyle
    let textWidth: Double

    static let lineStyle = DaybreakType.body.copy(lineHeight: 20)

    init(s: HomeUiState, textWidth: Double, fontScale: Double) {
        headline = s.headline
        line = s.line
        self.textWidth = textWidth
        headStyle = fitLongestWord(text: headline, style: DaybreakType.headline.copy(fontSize: 38, lineHeight: 38), width: textWidth, fontScale: fontScale)
    }

    /// The block's height in pixels, as Android measures it: the pill, 6, the headline, 8, the line.
    func heightPx(_ grid: PixelGrid) -> Int {
        let pill = max(grid.px(32), grid.px(14), grid.heightPx("0", streakTextStyle, width: nil))
        return pill + grid.px(6) + grid.heightPx(headline, headStyle, width: textWidth) + grid.px(8) + grid.heightPx(line, Self.lineStyle, width: textWidth)
    }
}

/// The streak pill, then the headline (38/38) and its line, on the left beside Sprig.
private struct HeadlineBlock: View {
    let words: HomeWords
    let streakDays: Int
    let ink: Color
    let grid: PixelGrid

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StreakPill(days: streakDays, ink: ink)
            Color.clear.frame(height: grid.snap(6))
            VStack(alignment: .leading, spacing: 0) {
                KeptText(words.headline, style: words.headStyle, color: ink).testTag("home_headline")
                Color.clear.frame(height: grid.snap(8))
                KeptText(words.line, style: HomeWords.lineStyle, color: ink).testTag("home_line")
            }
            .frame(width: words.textWidth, alignment: .leading)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// iPhone only: while a lock holds, Home says so and opens the in-app Locked screen, where Android
/// puts its lock screen in front of the locked app by itself. Built like "Lock is off" (an icon, a
/// bold title, the action on the right, the whole banner a button), in the purple tint.
private struct LockedBanner: View {
    let onOpen: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .circular)
        Button(action: onOpen) {
            HStack(alignment: .top, spacing: 12) {
                Icon(DaybreakIcons.Lock, tint: D.purple).frame(width: 20, height: 20).padding(.top, 1)
                KeptText(IPhoneCopy.lockedBannerTitle, style: DaybreakType.bodySmall.copy(fontWeight: .bold), color: D.purpleInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                KeptText(IPhoneCopy.lockedBannerAction, style: DaybreakType.bodySmall.copy(fontWeight: .extraBold), color: D.purple).fixedSize()
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
            .background(D.purpleTint, in: shape)
            .clipShape(shape)
        }
        .buttonStyle(HomePress(shape: shape))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(IPhoneCopy.lockedBannerAction)
    }
}

/// What a press looks like where Android draws a ripple: ink at 10% over the control.
struct HomePress<S: Shape>: ButtonStyle {
    let shape: S

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay { shape.fill(D.ink.opacity(configuration.isPressed ? 0.1 : 0)).allowsHitTesting(false) }
            .contentShape(Rectangle())
    }
}

private struct Banners: View {
    let s: HomeUiState
    let actions: HomeActions

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(homeBanners(s).enumerated()), id: \.offset) { _, banner in
                switch banner {
                case .locked:
                    LockedBanner(onOpen: actions.onOpenLocked).testTag("home_locked")
                case let .lockOff(body):
                    LockOffBanner(message: body, onFix: actions.onOpenPermissions).testTag("home_lock_off")
                case let .firstLanding(body):
                    FirstLandingBanner(onGotIt: actions.onFirstLandingSeen, body: body).testTag("home_first_landing")
                case .tooLate:
                    TooLateBanner().testTag("home_too_late")
                }
            }
        }
    }
}

private struct TodayHeader: View {
    let s: HomeUiState

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            KeptText("Today", style: DaybreakType.section, color: D.ink)
            Spacer(minLength: 0)
            if s.today.total > 0 {
                KeptText(HomeCopy.count(done: s.today.done, total: s.today.total), style: DaybreakType.bodySmall, color: D.muted, fontWeight: .semiBold, maxLines: 1)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Everything below the hill scrolls together (#218): banners, "Today" and the habits, the weekly
/// goal cards, then "Last 7 days" and the shield, which are no longer pinned. With no goal, the
/// "Add a weekly goal" row comes last instead, so an invitation does not push the week further down.
private struct HomePage: View {
    let s: HomeUiState
    let actions: HomeActions
    let shieldOpen: Bool
    let onToggleShield: () -> Void
    /// The page's width, from which the shield card takes its own.
    let width: Double

    @Environment(\.homeRenderScroll) private var renderScroll
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let roomy = HomeLayout.forHabitCount(s.today.total) == .roomy
        let hasGoals = !s.weeklyGoals.isEmpty
        // Lengths that are not whole pixels at this density go on the pixel grid, as Android puts them.
        let grid = PixelGrid(scale: displayScale)
        KeptScroll {
            VStack(alignment: .leading, spacing: grid.snap(roomy ? 10 : 8)) {
                if !homeBanners(s).isEmpty { Banners(s: s, actions: actions) }
                TodayHeader(s: s).padding(.horizontal, 4)
                if s.today.total == 0 { AddFirstHabitRow(onClick: actions.onOpenHabits).testTag("home_add_first") }
                ForEach(s.today.habits, id: \.id) { HomeHabitRow(h: $0, roomy: roomy, actions: actions) }
                if hasGoals { WeeklySection(goals: s.weeklyGoals, actions: actions, lockEndedToday: s.pastDue).padding(.top, 8) }
                VStack(alignment: .leading, spacing: 0) {
                    WeekSection(days: s.weekDots, best: s.sprig.bestStreak)
                    // The shield button's touch area is 48pt around a 28pt visual, so 10pt of the 12pt gap is inside it.
                    Spacer().frame(height: grid.snap(2))
                    ShieldButton(ready: s.sprig.shieldAvailable, open: shieldOpen, onToggle: onToggleShield, cardMaxWidth: width - 2 * (pageSide + 4))
                }
                .padding(EdgeInsets(top: grid.snap(14), leading: 4, bottom: hasGoals ? grid.snap(20) : 0, trailing: 4))
                .accessibilityElement(children: .contain)
                .testTag("home_week")
                if !hasGoals { WeeklySection(goals: s.weeklyGoals, actions: actions).padding(.top, grid.snap(4)).padding(.bottom, grid.snap(20)) }
            }
            .padding(.horizontal, pageSide)
            .accessibilityElement(children: .contain)
            .testTag("home_page")
            .offset(y: -renderScroll)
        }
        .scrollIndicators(.hidden)
        // The page moves only when it is taller than its room, as on Android.
        .scrollBounceBehavior(.basedOnSize)
    }
}

private let pageSide = 20.0

/// A habit on Home: `DaybreakHabitRow` plus the camera for photo habits (`photoTick`). The row
/// plays the tick haptic itself; for a photo habit it plays once the photo is saved, not on the
/// tap that opens the camera.
private struct HomeHabitRow: View {
    let h: HabitToday
    let roomy: Bool
    let actions: HomeActions

    @State private var camera = false
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let row = HomeHabit.of(h)
        DaybreakHabitRow(
            title: row.title,
            detail: row.detail,
            state: row.state,
            onTick: { tickHabit(row, actions: actions, snap: { camera = true }) },
            onUndo: { actions.onUndo(row.id) },
            photo: row.photo,
            roomy: roomy
        )
        // The row's whole pixels, as Android rounds its 68dp, so what follows starts where it does there.
        .frame(minHeight: PixelGrid(scale: displayScale).snap(roomy ? 68 : 56))
        .testTag("home_habit_\(row.id)")
        .photoTick(isPresented: $camera, directory: try? ProofFiles.directory()) { path in actions.onPhoto(row.id, path) }
    }
}

/// A tap on a habit still to do: a photo habit opens the camera (`snap`), any other is ticked.
func tickHabit(_ habit: HomeHabit, actions: HomeActions, snap: () -> Void) {
    if habit.photo { snap() } else { actions.onComplete(habit.id) }
}
