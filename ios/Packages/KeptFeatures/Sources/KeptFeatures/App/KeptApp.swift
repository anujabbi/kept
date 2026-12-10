// Port of the `KeptApp` composable in feature/app/KeptApp.kt and of what MainActivity does around
// it: pick the start (the restore question, onboarding or the tabs), show the three tabs with
// what is pushed above them, the tab bar, and the celebration over everything.

import KeptAnalytics
import KeptCore
import KeptData
import KeptUI
import SwiftUI

public struct KeptApp: View {
    private let deps: Dependencies
    @Bindable private var nav: AppNavigator
    private let seed: Bool
    private let lockFrom: Int?
    private let due: Int?

    @State private var vm: AppViewModel
    /// The shell's, not the host's, so the review ask after the evolve moment can tell whether
    /// the celebration is still up (#270).
    @State private var celebration: CelebrationViewModel
    /// The first screen is up: from here a change of start screen is a move between two screens.
    @State private var started = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.localReduceMotion) private var reduceMotion

    /// `seed`, `lockFrom` and `due` are the debug launch options (Android's `seed`, `lock_from` and
    /// `due` intent extras); a release build passes none.
    public init(deps: Dependencies, navigator: AppNavigator, seed: Bool = false, lockFrom: Int? = nil, due: Int? = nil) {
        self.deps = deps
        nav = navigator
        self.seed = seed
        self.lockFrom = lockFrom
        self.due = due
        _vm = State(initialValue: AppViewModel(deps: deps))
        _celebration = State(initialValue: CelebrationViewModel(deps: deps))
    }

    public var body: some View {
        ZStack {
            DaybreakColors.cream.ignoresSafeArea()
            switch vm.startDestination {
            case .restore:
                // "Welcome back." (#319): before anything else, with no tab bar and no
                // celebration over it.
                RestoreScreen(deps: deps, onChosen: { next in Task { await vm.restoreSettled(next) } })
                    .onAppear { report(.restore) }
                    .transition(.opacity)
                    .zIndex(1)
            case .onboarding:
                OnboardingScreen(deps: deps, onDone: { vm.onboardingDone() })
                    .transition(.opacity)
                    .zIndex(1)
            case .none:
                EmptyView()
            default:
                tabs.transition(.opacity).zIndex(1)
            }
        }
        // Leaving the restore question or onboarding is a move between two destinations on
        // Android, which its NavHost fades: one out and the other in, together. The first screen
        // is not a move, so it just appears. Each screen says where it is in the stack because a
        // view that is leaving a ZStack is otherwise drawn under everything, the cream included,
        // and would vanish at once instead of fading.
        .animation(started ? keptTween(reduceMotion: reduceMotion, durationMillis: Self.startSwapMs) : nil, value: vm.startDestination)
        .onChange(of: vm.startDestination) { started = true }
        .task {
            if lockFrom != nil || due != nil { await vm.setLockWindow(from: lockFrom ?? -1, due: due ?? -1) }
            if seed { await vm.seedDemo() } else { await vm.start() }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { Task { await vm.onResume() } }
        }
    }

    /// Navigation Compose's default fade between destinations (2.8: `tween(700)`).
    private static let startSwapMs = 700

    /// Everything after onboarding.
    private var tabs: some View {
        ZStack {
            VStack(spacing: 0) {
                // One tab on screen at a time, each with its own stack of pushed pages; a tab's
                // stack is kept by the navigator while another tab shows.
                Group {
                    switch nav.tab {
                    case .today: stack($nav.todayPath) { home }
                    case .sprig: stack($nav.sprigPath) { GalleryScreen(deps: deps) }
                    case .settings: stack($nav.settingsPath) { settings }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if nav.showBar {
                    KeptTabBar(selected: nav.tab, onSelect: { nav.openTab($0) })
                        .transition(.opacity)
                }
            }
            .animation(keptTween(reduceMotion: reduceMotion, durationMillis: 220), value: nav.showBar)
            // Above the tabs and the bar: the celebration is a full-screen moment, and it must be
            // able to cover whichever tab is open when the day is finished (issue #9).
            CelebrationHost(vm: celebration, onCarriedOn: {
                // The evolve moment may still be up under the celebration: then this one waits.
                askForReview(ReviewPrompt.keptDay, overlayShowing: nav.current == .reveal)
            })
            // The Locked screen covers everything, as Android's lock activity does. It is a layer
            // here, not a system presentation, so its sky can still set the status bar's colour.
            if nav.lockedShown {
                LockedScreen(deps: deps, showing: nav.lockedRaised, onClose: { nav.lockedShown = false })
                    .transition(.move(edge: .bottom))
                    .zIndex(1)
            }
        }
        .animation(keptTween(reduceMotion: reduceMotion, durationMillis: 300), value: nav.lockedShown)
        // One place for the whole graph, so a new destination cannot be added without a screen view.
        .onChange(of: nav.current, initial: true) { _, route in report(route) }
        .onChange(of: nav.lockedShown) { _, shown in report(shown ? .locked : nav.current) }
    }

    private func report(_ route: RoutePattern) {
        if let name = screenNameFor(route) { deps.analytics.screen(name: name) }
    }

    /// The review ask (#270) after a moment is carried on from; see `ReviewPrompter`. Android asks
    /// whether its own activity is resumed, which the lock screen and a break in front of it end.
    /// Here the Locked screen (and the break on it) is a layer over the tabs, so KEPT is covered
    /// while that layer is up or while KEPT is not the app in front.
    private func askForReview(_ moment: String?, overlayShowing: Bool) {
        let covered = nav.lockedShown || scenePhase != .active
        let prompter = deps.reviewPrompter
        Task { await prompter.ask(moment: moment, covered: covered, overlayShowing: overlayShowing) }
    }

    private func stack(_ path: Binding<[Route]>, @ViewBuilder root: () -> some View) -> some View {
        // A navigation stack gives its pages the safe area back. Every page draws its own sky to
        // the top edge and pads itself from `\.windowInsets`, so each one gives it up again.
        NavigationStack(path: path) {
            root()
                .ignoresSafeArea(.container)
                .hidesNavigationBar()
                .navigationDestination(for: Route.self) { route in
                    destination(route)
                        .ignoresSafeArea(.container)
                        .hidesNavigationBar()
                }
        }
    }

    private var home: some View {
        HomeScreen(
            deps: deps,
            onOpenRecap: { nav.navigateFrom(from: .home, to: .recap(date: $0)) },
            // A plain push, as on Android: an unlock that arrives while another page covers Home
            // still opens. Guarded only against opening the same one twice.
            onOpenReveal: { if nav.todayPath.last != .reveal(galleryId: $0) { nav.navigate(.reveal(galleryId: $0)) } },
            onOpenPermissions: { nav.navigateFrom(from: .home, to: .permissions) },
            onOpenHabits: { nav.navigateFrom(from: .home, to: .promises) },
            onAddWeeklyGoal: { nav.navigateFrom(from: .home, to: .weeklyGoalAdd) },
            onOpenLocked: { nav.openLocked() }
        )
        .environment(\.homeInFront, nav.current == .home)
    }

    private var settings: some View {
        SettingsScreen(
            deps: deps,
            onOpenExceptions: { nav.navigateFrom(from: .settings, to: .exceptions) },
            onOpenPromises: { nav.navigateFrom(from: .settings, to: .promises) },
            onOpenPermissions: { nav.navigateFrom(from: .settings, to: .permissions) },
            onOpenHistory: { nav.navigateFrom(from: .settings, to: .history) }
        )
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .recap(let date):
            RecapScreen(deps: deps, date: date, onClose: { nav.popFrom(.recap) }, onOpenSprigs: { nav.leaveRecapForSprigs() })
                .id(date)
        case .exceptions:
            ExceptionsScreen(deps: deps, onBack: { nav.popFrom(.exceptions) })
        case .promises:
            PromisesScreen(
                deps: deps,
                onBack: { nav.popFrom(.promises) },
                onAdd: { nav.navigateFrom(from: .promises, to: .habitAdd) },
                onEditHabit: { nav.navigateFrom(from: .promises, to: .habitEdit(habitId: $0)) },
                onEditGoal: { nav.navigateFrom(from: .promises, to: .weeklyGoalEdit(goalId: $0)) }
            )
        case .habitAdd:
            HabitEditScreen(deps: deps, habitId: nil, onClose: { nav.popFrom(.habitAdd) })
        case .habitEdit(let habitId):
            HabitEditScreen(deps: deps, habitId: habitId, onClose: { nav.popFrom(.habitEdit) })
        case .weeklyGoalAdd:
            WeeklyGoalEditScreen(deps: deps, goalId: nil, onClose: { nav.popFrom(.weeklyGoalAdd) })
        case .weeklyGoalEdit(let goalId):
            WeeklyGoalEditScreen(deps: deps, goalId: goalId, onClose: { nav.popFrom(.weeklyGoalEdit) })
        case .permissions:
            PermissionsScreen(deps: deps, onBack: { nav.popFrom(.permissions) })
        case .history:
            HistoryScreen(deps: deps, onBack: { nav.popFrom(.history) }, onOpenRecap: { nav.navigateFrom(from: .history, to: .recap(date: $0)) })
        case .reveal(let galleryId):
            // "Sprig is now {Form}" (issue #130) replaces the old reveal, at the same moment.
            SprigEvolvesScreen(
                deps: deps, galleryId: galleryId, onClose: { nav.popFrom(.reveal) },
                onCarriedOn: { form in askForReview(ReviewPrompt.formKey(form), overlayShowing: celebration.showing) }
            )
        }
    }
}

extension View {
    /// Every page draws its own header on its own sky; the system's navigation bar is never shown.
    fileprivate func hidesNavigationBar() -> some View {
        #if os(iOS)
        toolbar(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }
}
