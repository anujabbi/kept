// Port of feature/onboarding/OnboardingScreen.kt.

import Foundation
import KeptAccount
import KeptAnalytics
import KeptCore
import KeptData
import KeptUI
import Observation
import SwiftUI

/// Onboarding's screens, in order: `welcome`, then steps 1 to `onboardingSteps`.
public enum OnboardingStep {
    public static let welcome = 0
    /// Sign in, optional (#193): the first step, owner decision 2026-11-25.
    public static let account = 1
    public static let habits = 2
    public static let lockWindow = 3
    public static let shutdown = 4
    public static let exceptions = 5
    public static let permissions = 6
    public static let ready = 7
}

public struct OnboardingState: Equatable, Sendable {
    /// `OnboardingStep.welcome`, or the step number the progress bar shows (1 to 7).
    public var step: Int
    public var chosen: [HabitTemplate]
    /// The shutdown step's night window on its two sliders, 11:00 pm to 7:00 am to begin with (#218).
    /// Continue turns it on and Skip off; Back keeps both times. "Start today" writes it
    /// (`onboardingShutdown`).
    public var shutdown: NightSetting
    /// The lock window step's window: the stored one (brought inside the bar) until the person moves it.
    public var window: LockWindowRules.Window
    /// True once the person moved the window; only then does "Start today" write it.
    public var windowTouched: Bool
    public var saving: Bool
    /// How often each ticked habit happens (#205): days a week by title for a some-days habit; a
    /// title not here is every day. Only titles in `chosen` count (`daysOf`).
    public var weeklyDays: [String: Int]
    /// The promise (#218), while it is open: for a ticked habit's chip, or for "Add your own".
    public var promise: OnboardingPromise?
    /// The sign-in step's buttons and its error line (#193).
    public var signIn: SignInUi

    public init(
        step: Int = OnboardingStep.welcome,
        chosen: [HabitTemplate] = [HabitTemplates.list[0], HabitTemplates.list[1]],
        shutdown: NightSetting = NightSetting(enabled: true),
        window: LockWindowRules.Window = LockWindowRules.normalize(fromMinute: KeptData.Settings().lockFromMinute, dueMinute: KeptData.Settings().dueMinute),
        windowTouched: Bool = false,
        saving: Bool = false,
        weeklyDays: [String: Int] = [OnboardingCadence.exercise: OnboardingCadence.exerciseDays],
        promise: OnboardingPromise? = nil,
        signIn: SignInUi = .idle
    ) {
        self.step = step
        self.chosen = chosen
        self.shutdown = shutdown
        self.window = window
        self.windowTouched = windowTouched
        self.saving = saving
        self.weeklyDays = weeklyDays
        self.promise = promise
        self.signIn = signIn
    }

    /// Every ticked habit: the camera permission step asks for any photo habit, weekly or not.
    public var hasPhotoHabit: Bool { chosen.contains { $0.proofType == .photo } }

    /// Days a week for a ticked some-days habit; nil for every day (or not ticked).
    public func daysOf(_ title: String) -> Int? {
        chosen.contains { $0.title == title } ? weeklyDays[title] : nil
    }

    public var daily: [HabitTemplate] { chosen.filter { daysOf($0.title) == nil } }
    public var weekly: [HabitTemplate] { chosen.filter { daysOf($0.title) != nil } }

    /// `HabitLimits` counts every-day habits only; weekly goals have their own limit, as in Settings.
    public var atLimit: Bool { !HabitLimits.canAdd(daily.count) }

    /// Continue needs one every-day habit: a day with none never counts toward the streak.
    public var canContinue: Bool { !daily.isEmpty }

    /// The ticked habit `title` as its promise reads it.
    public func promiseOf(_ title: String) -> PromiseDraft? {
        chosen.first { $0.title == title }.map { t in
            PromiseRules.ofHabit(title: t.title, proof: t.proofType, target: t.targetValue, unit: t.unit).withDays(daysOf(t.title))
        }
    }

    /// What the open promise's days list allows: the counts leave out the habit it is open for, so
    /// at three weekly goals the weekly choices are off unless this habit is one of them.
    public var promiseLimits: PromiseLimits {
        let others = chosen.filter { $0.title != promise?.title }
        return PromiseLimits.new(daily: others.filter { daysOf($0.title) == nil }.count, weekly: others.filter { daysOf($0.title) != nil }.count)
    }

    /// Names Done refuses: every other ticked habit, since onboarding tells habits apart by name.
    public var promiseTaken: Set<String> { Set(chosen.map(\.title).filter { $0 != promise?.title }) }
}

/// The open promise: for ticked habit `title`, or a new habit ("Add your own") when nil.
public struct OnboardingPromise: Equatable, Sendable {
    public var title: String?
    public var draft: PromiseDraft

    public init(title: String?, draft: PromiseDraft) {
        self.title = title
        self.draft = draft
    }
}

/// The habits step's how-often rules (#205).
public enum OnboardingCadence {
    /// The one preset that starts weekly, matched by title.
    public static let exercise = "Exercise"
    public static let exerciseDays = 4

    /// The cadence a habit gets when ticked: the Exercise preset 4 days a week while there is room
    /// for another weekly goal; everything else, and Exercise at the limit, every day.
    public static func defaultFor(s: OnboardingState, t: HabitTemplate) -> Int? {
        t.title == exercise && HabitTemplates.list.contains(t) && WeeklyGoalRules.canAdd(s.weekly.count) ? exerciseDays : nil
    }
}

/// The state changes behind every onboarding tap, pure so they are unit tested. The view model
/// applies them to its state.
public enum OnboardingFlow {
    /// Ticking applies the default cadence (`OnboardingCadence.defaultFor`); unticking drops it.
    public static func toggle(s: OnboardingState, t: HabitTemplate) -> OnboardingState {
        var next = s
        if s.chosen.contains(where: { $0.title == t.title }) {
            next.chosen = s.chosen.filter { $0.title != t.title }
            next.weeklyDays[t.title] = nil
            return next
        }
        let days = OnboardingCadence.defaultFor(s: s, t: t)
        if days == nil && s.atLimit { return s }
        next.weeklyDays[t.title] = days
        next.chosen = s.chosen + [t]
        return next
    }

    /// A ticked habit's chip opens its promise, filled in.
    public static func openPromise(s: OnboardingState, title: String) -> OnboardingState {
        guard let draft = s.promiseOf(title) else { return s }
        var next = s
        next.promise = OnboardingPromise(title: title, draft: draft)
        return next
    }

    /// "Add your own" opens an empty promise on "Something else…", every day.
    public static func openAddHabit(_ s: OnboardingState) -> OnboardingState {
        if s.atLimit { return s }
        var next = s
        next.promise = OnboardingPromise(title: nil, draft: PromiseDraft(activity: "", days: nil).somethingElse())
        return next
    }

    /// Done on the promise: the habit it was open for becomes `d` (renamed, a new amount, every day
    /// or some days a week), or `d` is added, ticked. Taken names and choices the limits turn off
    /// are refused, as the screen refuses them. The promise stays open (as it opened) while
    /// Sprig cheers; `closePromise` closes it.
    public static func promiseDone(s: OnboardingState, d: PromiseDraft) -> OnboardingState {
        guard let p = s.promise else { return s }
        if !d.canSave || s.promiseTaken.contains(where: { $0.caseInsensitiveCompare(d.name) == .orderedSame }) || !s.promiseLimits.allows(d.days) { return s }
        let at = s.chosen.firstIndex { $0.title == p.title }
        let t = d.template(at.map { s.chosen[$0] })
        var next = s
        if let at { next.chosen[at] = t } else { next.chosen.append(t) }
        next.weeklyDays[p.title ?? ""] = nil
        next.weeklyDays[t.title] = d.days
        return next
    }

    /// Cancel, Back, or the end of Sprig's cheer.
    public static func closePromise(_ s: OnboardingState) -> OnboardingState {
        var next = s
        next.promise = nil
        return next
    }

    public static func pickShutdownFrom(s: OnboardingState, minute: Int) -> OnboardingState {
        var next = s
        next.shutdown = NightSliders.pickFrom(w: s.shutdown, from: minute)
        return next
    }

    public static func pickShutdownUntil(s: OnboardingState, minute: Int) -> OnboardingState {
        var next = s
        next.shutdown = NightSliders.pickUntil(w: s.shutdown, until: minute)
        return next
    }

    /// "Continue" on the shutdown step: night lockdown on at the slider times.
    public static func continueShutdown(_ s: OnboardingState) -> OnboardingState {
        var on = s
        on.shutdown.enabled = true
        return next(on)
    }

    /// "Skip" on the shutdown step: no night lockdown; the times stay for Back.
    public static func skipShutdown(_ s: OnboardingState) -> OnboardingState {
        var off = s
        off.shutdown.enabled = false
        return next(off)
    }

    public static func setWindow(s: OnboardingState, w: LockWindowRules.Window) -> OnboardingState {
        var next = s
        next.window = w
        next.windowTouched = true
        return next
    }

    /// A sign-in button tapped: both wait until the account layer answers (#193).
    public static func startSignIn(_ s: OnboardingState) -> OnboardingState {
        var next = s
        next.signIn = .busy
        return next
    }

    /// Signed in goes on to the habits step; anything else stays, with one short line and Skip.
    /// An answer that lands after the person went back a step only clears the button.
    public static func signInFinished(s: OnboardingState, r: SignInResult) -> OnboardingState {
        var answered = s
        if s.step != OnboardingStep.account {
            answered.signIn = .idle
            return answered
        }
        if r == .success {
            answered.signIn = .idle
            return next(answered)
        }
        answered.signIn = r.toUi()
        return answered
    }

    /// "Skip" on the sign-in step: nothing is asked of the account layer.
    public static func skipAccount(_ s: OnboardingState) -> OnboardingState {
        var skipped = s
        skipped.signIn = .idle
        return next(skipped)
    }

    /// The habits step holds until one habit is every day.
    public static func next(_ s: OnboardingState) -> OnboardingState {
        if s.step == OnboardingStep.habits && !s.canContinue { return s }
        var next = s
        next.step = min(s.step + 1, onboardingSteps)
        next.promise = nil
        return next
    }

    /// Back from any step keeps every choice, promises included: only the step moves (or the promise closes).
    public static func back(_ s: OnboardingState) -> OnboardingState {
        var back = s
        if s.promise != nil {
            back.promise = nil
        } else {
            back.step = max(s.step - 1, OnboardingStep.welcome)
        }
        return back
    }
}

extension PromiseDraft {
    /// The habit a promise makes in onboarding. A preset keeps its icon while its name stays;
    /// anything else gets the icon for its name. A photo promise is the photo habit it was.
    public func template(_ old: HabitTemplate?) -> HabitTemplate {
        let h = habit()
        let icon: String
        if let old, old.title == name {
            icon = old.iconKey
        } else {
            icon = HabitTemplates.list.first { $0.title == name }?.iconKey ?? iconKey
        }
        return HabitTemplate(title: name, iconKey: icon, proofType: h.proof, targetValue: h.savedTarget, unit: h.savedUnit)
    }
}

/// Onboarding's state and what it writes. Android's `Context`, work scheduler and lock service
/// have no counterpart: everything comes from `Dependencies`, and where Android starts the service
/// and schedules its workers this calls `Dependencies.stateChanged()`.
@MainActor @Observable
public final class OnboardingViewModel {
    public private(set) var state = OnboardingState()

    /// Who is signed in, for the sign-in step (#193).
    public private(set) var account: AccountState

    /// iPhone only: true when the sign-in running (or last run) was Apple's, so its button is the
    /// one that reads "Signing in…".
    public private(set) var signingInWithApple = false

    @ObservationIgnored private let deps: Dependencies

    public init(deps: Dependencies) {
        self.deps = deps
        account = deps.accounts.current
    }

    public var permissions: any PermissionsSource { deps.permissions }

    /// Reads the stored lock window, then follows the account until cancelled; the screen calls it
    /// from `.task`.
    public func run() async {
        // The lock window step starts from the stored window, which a re-run of onboarding may have changed.
        if let s = try? await deps.prefs.currentSettings(), !state.windowTouched {
            state.window = LockWindowRules.normalize(fromMinute: s.lockFromMinute, dueMinute: s.dueMinute)
        }
        for await who in deps.accounts.account() { account = who }
    }

    public func toggle(_ t: HabitTemplate) { state = OnboardingFlow.toggle(s: state, t: t) }
    public func openAddHabit() { state = OnboardingFlow.openAddHabit(state) }
    public func openPromise(_ title: String) { state = OnboardingFlow.openPromise(s: state, title: title) }
    public func promiseDone(_ d: PromiseDraft) { state = OnboardingFlow.promiseDone(s: state, d: d) }
    public func closePromise() { state = OnboardingFlow.closePromise(state) }
    public func pickShutdownFrom(_ minute: Int) { state = OnboardingFlow.pickShutdownFrom(s: state, minute: minute) }
    public func pickShutdownUntil(_ minute: Int) { state = OnboardingFlow.pickShutdownUntil(s: state, minute: minute) }
    public func continueShutdown() { state = OnboardingFlow.continueShutdown(state) }
    public func skipShutdown() { state = OnboardingFlow.skipShutdown(state) }
    public func setWindow(_ w: LockWindowRules.Window) { state = OnboardingFlow.setWindow(s: state, w: w) }
    public func next() { state = OnboardingFlow.next(state) }
    public func back() { state = OnboardingFlow.back(state) }
    public func skipAccount() { state = OnboardingFlow.skipAccount(state) }

    /// Runs Google's sheet; a tap while a sheet is open does nothing.
    public func signIn() {
        startSignIn(apple: false) { await $0.signInWithGoogle() }
    }

    /// iPhone only: runs the Sign in with Apple sheet, under the same rules as `signIn`.
    public func signInWithApple() {
        startSignIn(apple: true) { await $0.signInWithApple() }
    }

    private func startSignIn(apple: Bool, _ attempt: @escaping @Sendable (any AccountRepository) async -> SignInResult) {
        if state.signIn == .busy { return }
        state = OnboardingFlow.startSignIn(state)
        signingInWithApple = apple
        let accounts = deps.accounts
        Task {
            let r = await attempt(accounts)
            state = OnboardingFlow.signInFinished(s: state, r: r)
        }
    }

    /// Onboarding is one destination but seven screens to the person walking it, so the step, not
    /// the route, is what a funnel needs (issue #10). Steps are numbered as the progress bar
    /// shows them, from 1; the welcome screen before them is not a step.
    public func reportStepViewed(_ step: Int) {
        deps.analytics.screen(name: Screens.onboarding, properties: [AnalyticsProperties.onboardingStep: step])
        deps.analytics.capture(event: AnalyticsEvents.onboardingStepViewed, properties: [AnalyticsProperties.step: step])
    }

    /// One Grant tap, answered (issue #10).
    public func reportPermissionAnswer(kind: PermissionKind, granted: Bool) {
        deps.analytics.capture(
            event: granted ? AnalyticsEvents.permissionGranted : AnalyticsEvents.permissionDenied,
            properties: [AnalyticsProperties.permission: kind.eventValue]
        )
    }

    /// Persists the every-day habits and the first-use date when leaving the habits step so the
    /// exceptions and permission steps can already use them. Weekly goals, the shutdown time and the
    /// lock window are written on "Start today" (the window only if it was moved): see
    /// `weeklyGoalPlans`, `onboardingShutdown` and `onboardingLockWindow`.
    @discardableResult
    public func persistDraft() -> Task<Void, Never> {
        Task { await writeDraft() }
    }

    private func writeDraft() async {
        let s = state
        try? await deps.habits.replaceAll(s.dailyHabitRows(deps.time.nowMillis()))
        let today = deps.time.today()
        try? await deps.prefs.updateSettings { $0.onboardingDraft(today) }
    }

    /// "Start today": writes everything, brings the lock and the reminders in line with it, and
    /// then calls `onDone`.
    @discardableResult
    public func finish(_ onDone: @escaping () -> Void) -> Task<Void, Never> {
        Task {
            state.saving = true
            await writeDraft()
            let s = state
            // Replaces rather than adds: a "Start today" retried after the process died between this
            // and onboardingFinished must not add the goals twice (review on #210).
            try? await deps.weeklyGoals.replaceAll(s.weeklyGoalPlans)
            // The habits and goals are in place: today's record counts them. Android's watchdog
            // does this as a side effect; the iPhone has none.
            try? await deps.habits.syncCounts(date: deps.time.todayKey())
            let today = deps.time.today()
            let window = s.windowTouched ? s.window : nil
            try? await deps.prefs.updateSettings {
                $0.onboardingShutdown(s.shutdown).onboardingLockWindow(window).onboardingFinished(today)
            }
            // Where Android starts the lock service and schedules its workers.
            await deps.stateChanged()
            // Every ticked row, daily or weekly, as before #205: no new analytics.
            deps.analytics.capture(event: AnalyticsEvents.onboardingCompleted, properties: [AnalyticsProperties.habitCount: s.chosen.count])
            onDone()
        }
    }
}

extension OnboardingState {
    /// The cards the permissions step shows, in the page's order: the camera only when a photo
    /// habit was picked and this device can take a photo.
    func permissionKinds(hasCamera: Bool) -> [PermissionKind] {
        RequiredPermissions.cards.filter { $0 != .camera || (hasPhotoHabit && hasCamera) }
    }
}

/// Onboarding in Daybreak (spec, Welcome and Onboarding): the welcome screen, then seven steps with
/// a progress bar and a back arrow. Back goes back a step (closing the promise first) and keeps
/// every choice. An iPhone has no system Back: the arrow is on every step, and VoiceOver's escape
/// gesture does the same.
public struct OnboardingScreen: View {
    private let deps: Dependencies
    private let onDone: () -> Void
    @State private var vm: OnboardingViewModel
    @State private var slide = StepSlide()
    @Environment(\.localReduceMotion) private var reduceMotion

    public init(deps: Dependencies, onDone: @escaping () -> Void) {
        self.init(vm: OnboardingViewModel(deps: deps), deps: deps, onDone: onDone)
    }

    /// The screen over a view model a test holds, to move it from outside.
    init(vm: OnboardingViewModel, deps: Dependencies, onDone: @escaping () -> Void) {
        self.deps = deps
        self.onDone = onDone
        _vm = State(initialValue: vm)
    }

    public var body: some View {
        let s = vm.state
        GeometryReader { geometry in
            // Noted before the steps are built, so the one that comes in and the one that leaves
            // both slide the way of this change.
            let _ = slide.show(step: s.step, width: Double(geometry.size.width))
            ZStack {
                step(s)
                    .id(s.step)
                    .transition(StepSlideTransition(slide: slide))
                    // The newest step is drawn over the one that leaves.
                    .zIndex(Double(slide.changes))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Android's default for a slide: a spring with no bounce. None with reduce motion.
            .animation(reduceMotion ? nil : StepSlide.spring, value: s.step)
        }
        // The page under a step that slides, so nothing shows through beside it.
        .background(DaybreakColors.cream)
        .accessibilityAction(.escape) { if vm.state.step > OnboardingStep.welcome { vm.back() } }
        .task { await vm.run() }
        .task(id: s.step) { if s.step > OnboardingStep.welcome { vm.reportStepViewed(s.step) } }
    }

    @ViewBuilder private func step(_ s: OnboardingState) -> some View {
        switch s.step {
        case OnboardingStep.welcome:
            WelcomeStep(onStart: vm.next)
        case OnboardingStep.account:
            AccountStep(
                signIn: s.signIn,
                signedInAs: OnboardingScreen.signedInAs(vm.account),
                onSignIn: vm.signIn,
                onBack: vm.back,
                onContinue: vm.next,
                onSkip: vm.skipAccount,
                signingInWithApple: vm.signingInWithApple,
                onSignInWithApple: vm.signInWithApple
            )
        case OnboardingStep.habits:
            if let promise = s.promise {
                OnboardingPromisePage(s: s, onDone: vm.promiseDone, onClose: vm.closePromise)
                    // Keyed by the habit it opened for, so another habit's promise starts fresh.
                    .id(promise.title ?? "new")
            } else {
                HabitsStep(
                    s: s, onToggle: vm.toggle, onCadence: vm.openPromise, onAddOwn: vm.openAddHabit, onBack: vm.back,
                    onContinue: {
                        if s.canContinue {
                            vm.persistDraft()
                            vm.next()
                        }
                    }
                )
            }
        case OnboardingStep.lockWindow:
            LockWindowStep(window: s.window, onChange: vm.setWindow, onBack: vm.back, onContinue: vm.next)
        case OnboardingStep.shutdown:
            ShutdownStep(
                night: s.shutdown, onFrom: vm.pickShutdownFrom, onUntil: vm.pickShutdownUntil,
                onBack: vm.back, onContinue: vm.continueShutdown, onSkip: vm.skipShutdown
            )
        case OnboardingStep.exceptions:
            ExceptionsBody(deps: deps, mode: .onboarding, onBack: vm.back, onContinue: vm.next)
        case OnboardingStep.permissions:
            PermissionsBody(
                mode: .onboarding, perms: vm.permissions, kinds: s.permissionKinds(hasCamera: hasCamera()),
                onAnswer: vm.reportPermissionAnswer, onBack: vm.back, onContinue: vm.next
            )
        default:
            ReadyStep(saving: s.saving, hasWeeklyGoal: !s.weekly.isEmpty, onBack: vm.back, onStart: { vm.finish(onDone) })
        }
    }

    /// Who the sign-in step says is signed in: the email, else the name; nil when no one is.
    static func signedInAs(_ account: AccountState) -> String? {
        guard case .signedIn(let email, let displayName) = account else { return nil }
        return email ?? displayName ?? ""
    }
}

/// How a step change moves the screen: the new step comes in from a third of the width to the
/// right while the old one leaves a third to the left, and the other way round going back
/// (Android's `slideInHorizontally { it / 3 }` with `slideOutHorizontally { -it / 3 }`).
///
/// A class, and not observed: the step that leaves reads it too, and SwiftUI keeps that step's
/// transition as it was last drawn, before the direction of this change was known.
@MainActor
final class StepSlide {
    private var step: Int?
    private var width = 0.0
    /// True when the last change went to a later step.
    private(set) var forward = true
    /// How many step changes there have been.
    private(set) var changes = 0

    /// Compose's default for a slide: a spring with no bounce at `Spring.StiffnessMediumLow`.
    static let spring = Animation.interpolatingSpring(mass: 1, stiffness: 400, damping: 40)

    /// The step on show now, on a screen `width` wide. A step other than the last one shown is a change.
    func show(step: Int, width: Double) {
        self.width = width
        if let last = self.step, last != step {
            forward = step > last
            changes += 1
        }
        self.step = step
    }

    /// Where a step that comes in starts from.
    var enter: Double { (forward ? 1 : -1) * width / 3 }
    /// Where a step that leaves ends up.
    var exit: Double { -enter }
}

private struct StepSlideTransition: Transition {
    let slide: StepSlide

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.offset(x: phase == .willAppear ? slide.enter : phase == .didDisappear ? slide.exit : 0)
    }
}
