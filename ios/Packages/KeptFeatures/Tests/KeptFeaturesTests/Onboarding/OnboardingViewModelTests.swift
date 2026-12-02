import KeptAccount
import KeptAnalytics
import KeptCore
import KeptData
import KeptUI
import Testing
@testable import KeptFeatures

/// The onboarding view model over a real store, for what the Android tests reach only through a
/// running app or not at all: the stored lock window, the draft, everything "Start today" writes
/// and sets off, what is reported, and the two sign-ins. No Kotlin file behind this one.
/// Monday 23 November 2026, 9:00.
@MainActor
struct OnboardingViewModelTests {
    private let world: OnboardingWorld

    init() throws {
        world = try OnboardingWorld("2026-11-23", "09:00")
    }

    /// A view model following its store, as the screen runs it.
    private func running() -> (vm: OnboardingViewModel, task: Task<Void, Never>) {
        let vm = OnboardingViewModel(deps: world.deps)
        return (vm, Task { await vm.run() })
    }

    // The lock window

    @Test func theLockWindowStepStartsFromTheStoredWindow() async throws {
        try await world.deps.prefs.updateSettings { var s = $0; s.lockFromMinute = 6 * 60; s.dueMinute = 22 * 60 + 15; return s }
        let (vm, task) = running()
        defer { task.cancel() }
        await world.await("the stored window") { vm.state.window == LockWindowRules.Window(fromMinute: 6 * 60, dueMinute: 22 * 60 + 15) }
        #expect(!vm.state.windowTouched)
        // Untouched, "Start today" leaves the stored window as it was.
        await vm.finish {}.value
        let after = try await world.settings()
        #expect(after.lockFromMinute == 6 * 60)
        #expect(after.dueMinute == 22 * 60 + 15)
    }

    @Test func aStoredWindowOutsideTheBarIsBroughtInsideIt() async throws {
        // A window that runs past midnight, as Settings allows.
        try await world.deps.prefs.updateSettings { var s = $0; s.lockFromMinute = 22 * 60; s.dueMinute = 60; return s }
        let (vm, task) = running()
        defer { task.cancel() }
        let inside = LockWindowRules.normalize(fromMinute: 22 * 60, dueMinute: 60)
        await world.await("the window inside the bar") { vm.state.window == inside }
        #expect(inside == LockWindowRules.Window(fromMinute: LockWindowRules.latestFromMin, dueMinute: LockWindowRules.latestDueMin))
    }

    @Test func aWindowThePersonMovedIsNotReplacedByTheStoredOne() async throws {
        try await world.deps.prefs.updateSettings { var s = $0; s.lockFromMinute = 6 * 60; return s }
        let vm = OnboardingViewModel(deps: world.deps)
        let moved = LockWindowRules.Window(fromMinute: 8 * 60, dueMinute: 20 * 60)
        vm.setWindow(moved)
        let task = Task { await vm.run() }
        defer { task.cancel() }
        // The account is followed only after the stored window was read.
        world.accounts.set(.signedIn(email: "sam@example.com", displayName: nil))
        await world.await("the account") { vm.account == .signedIn(email: "sam@example.com", displayName: nil) }
        #expect(vm.state.window == moved)
    }

    // The draft and "Start today"

    @Test func continueOnTheHabitsStepStoresTheEveryDayHabitsAndTheFirstUseDate() async throws {
        let vm = OnboardingViewModel(deps: world.deps)
        vm.toggle(HabitTemplates.list[4]) // Tidy room on
        await vm.persistDraft().value
        #expect(try await world.habitTitles() == ["Read", "Tidy room"])
        // Weekly goals wait for "Start today".
        #expect(try await world.goals().isEmpty)
        let stored = try await world.settings()
        #expect(stored.firstUseDate == LocalDate.of(2026, 11, 23))
        #expect(!stored.onboardingDone)
        #expect(world.seams.refreshed == 0)
    }

    @Test func startTodayWritesTheSettingsCountsTodayAndBringsTheLockAndRemindersInLine() async throws {
        let vm = OnboardingViewModel(deps: world.deps)
        vm.setWindow(LockWindowRules.Window(fromMinute: 8 * 60, dueMinute: 20 * 60 + 30))
        vm.pickShutdownFrom(22 * 60)
        vm.pickShutdownUntil(6 * 60 + 45)
        vm.continueShutdown()
        var done = 0
        let finishing = vm.finish { done += 1 }
        await finishing.value
        #expect(done == 1)
        // "Starting…" stays until the shell takes the screen away.
        #expect(vm.state.saving)

        let stored = try await world.settings()
        #expect(stored.onboardingDone)
        #expect(stored.onboardingStep == onboardingSteps)
        #expect(stored.firstLandingPending)
        #expect(stored.firstUseDate == LocalDate.of(2026, 11, 23))
        #expect(stored.lockFromMinute == 8 * 60)
        #expect(stored.dueMinute == 20 * 60 + 30)
        #expect(stored.nightLockEnabled)
        #expect(stored.nightFromMinute == 22 * 60)
        #expect(stored.nightUntilMinute == 6 * 60 + 45)
        #expect(stored.breakDurationMin == Settings().breakDurationMin)

        // Today's record counts the one every-day habit (Read); Exercise is a weekly goal.
        let today = try await world.database.dayRecordDao().get("2026-11-23")
        #expect(today?.habitsTotal == 1)
        #expect(today?.habitsDone == 0)

        // Where Android starts its lock service and schedules its workers.
        #expect(world.seams.refreshed == 1)
        #expect(world.seams.rescheduled == 1)

        // Every ticked row, daily or weekly.
        #expect(world.analytics.events == [.init(name: "onboarding_completed", properties: ["habit_count": .int(2)])])
    }

    @Test func skipOnTheShutdownStepStoresNightLockdownOff() async throws {
        let vm = OnboardingViewModel(deps: world.deps)
        vm.pickShutdownFrom(22 * 60)
        vm.skipShutdown()
        await vm.finish {}.value
        let stored = try await world.settings()
        #expect(!stored.nightLockEnabled)
        #expect(stored.nightFromMinute == Settings().nightFromMinute)
    }

    // What is reported

    @Test func aStepIsReportedAsAScreenViewAndAnEventWithItsNumber() {
        let vm = OnboardingViewModel(deps: world.deps)
        vm.reportStepViewed(OnboardingStep.lockWindow)
        #expect(world.analytics.screens == [.init(name: "Onboarding", properties: ["onboarding_step": .int(3)])])
        #expect(world.analytics.events == [.init(name: "onboarding_step_viewed", properties: ["step": .int(3)])])
    }

    @Test func aGrantTapIsReportedWithItsAnswer() {
        let vm = OnboardingViewModel(deps: world.deps)
        vm.reportPermissionAnswer(kind: .screenTime, granted: true)
        vm.reportPermissionAnswer(kind: .notifications, granted: false)
        #expect(world.analytics.events == [
            .init(name: "permission_granted", properties: ["permission": .string("screen_time")]),
            .init(name: "permission_denied", properties: ["permission": .string("notifications")]),
        ])
    }

    // Sign in

    private func step(_ vm: OnboardingViewModel) -> AccountStep {
        AccountStep(
            signIn: vm.state.signIn, signedInAs: OnboardingScreen.signedInAs(vm.account), onSignIn: vm.signIn, onBack: vm.back,
            onContinue: vm.next, onSkip: vm.skipAccount, signingInWithApple: vm.signingInWithApple, onSignInWithApple: vm.signInWithApple
        )
    }

    @Test func theStepOffersAppleAboveGoogleThenSkip() {
        let vm = OnboardingViewModel(deps: world.deps)
        #expect(step(vm).buttons == [.apple(title: "Sign in with Apple", enabled: true), .google(busy: false, enabled: true), .skip])
        #expect(step(vm).buttons.map(\.tag) == ["account_sign_in_apple", "account_sign_in", "onboarding_skip"])
    }

    @Test func whileGooglesSheetIsOpenBothButtonsWaitAndASecondTapAsksNothing() async {
        let (vm, task) = running()
        defer { task.cancel() }
        vm.next()
        world.accounts.hold()
        vm.signIn()
        #expect(vm.state.signIn == .busy)
        #expect(step(vm).buttons == [.apple(title: "Sign in with Apple", enabled: false), .google(busy: true, enabled: false), .skip])
        // A second tap on either button, should one get through, starts nothing.
        vm.signIn()
        vm.signInWithApple()
        await world.await("the sheet") { world.accounts.calls == ["google"] }
        world.accounts.release()
        await world.await("the habits step") { vm.state.step == OnboardingStep.habits }
        #expect(vm.state.signIn == .idle)
        #expect(world.accounts.calls == ["google"])
        // Back on the step, it says who is signed in and offers Continue.
        await world.await("the account") { vm.account != .signedOut }
        vm.back()
        #expect(step(vm).buttons == [.continue])
        #expect(step(vm).signedInLine == "Signed in as sam.rivera@gmail.com")
    }

    @Test func whileApplesSheetIsOpenItsButtonReadsSigningInAndGooglesWaits() async {
        let vm = OnboardingViewModel(deps: world.deps)
        vm.next()
        world.accounts.hold()
        vm.signInWithApple()
        #expect(vm.state.signIn == .busy)
        #expect(step(vm).buttons == [.apple(title: "Signing in…", enabled: false), .google(busy: false, enabled: false), .skip])
        vm.signIn()
        await world.await("the sheet") { world.accounts.calls == ["apple"] }
        world.accounts.release()
        await world.await("the habits step") { vm.state.step == OnboardingStep.habits }
        #expect(world.accounts.calls == ["apple"])
    }

    @Test func aCancelledAppleSignInStaysOnTheStepWithItsLineAndEveryButtonUsable() async {
        let vm = OnboardingViewModel(deps: world.deps)
        vm.next()
        world.accounts.nextSignIn(.cancelled)
        vm.signInWithApple()
        await world.await("the answer") { vm.state.signIn != .busy }
        #expect(vm.state.step == OnboardingStep.account)
        #expect(step(vm).errorLine == "Sign-in cancelled.")
        #expect(step(vm).buttons == [.apple(title: "Sign in with Apple", enabled: true), .google(busy: false, enabled: true), .skip])
    }

    /// #193: an answer that lands after Back must not move the person on.
    @Test func anAnswerThatLandsAfterBackOnlyClearsTheButtons() async {
        let vm = OnboardingViewModel(deps: world.deps)
        vm.next()
        world.accounts.hold()
        vm.signIn()
        vm.back()
        world.accounts.release()
        await world.await("the answer") { vm.state.signIn == .idle }
        #expect(vm.state.step == OnboardingStep.welcome)
    }

    @Test func theStepNamesWhoIsSignedInByEmailThenName() {
        #expect(OnboardingScreen.signedInAs(.signedOut) == nil)
        #expect(OnboardingScreen.signedInAs(.restoring) == nil)
        #expect(OnboardingScreen.signedInAs(.signedIn(email: "sam@example.com", displayName: "Sam")) == "sam@example.com")
        #expect(OnboardingScreen.signedInAs(.signedIn(email: nil, displayName: "Sam")) == "Sam")
        #expect(OnboardingScreen.signedInAs(.signedIn(email: nil, displayName: nil)) == "")
    }

    // Permissions

    @Test func theCameraCardShowsOnlyWithAPhotoHabitOnAPhoneThatHasACamera() {
        let plain = OnboardingState()
        let photo = OnboardingFlow.toggle(s: plain, t: HabitTemplates.list[4]) // Tidy room
        #expect(photo.hasPhotoHabit)
        #expect(plain.permissionKinds(hasCamera: true) == [.screenTime, .notifications])
        #expect(photo.permissionKinds(hasCamera: true) == [.screenTime, .notifications, .camera])
        #expect(photo.permissionKinds(hasCamera: false) == [.screenTime, .notifications])
    }

    // The slide between steps

    @Test func aStepComesInFromTheSideItIsGoingToAndTheOldOneLeavesTheOtherWay() {
        let slide = StepSlide()
        slide.show(step: OnboardingStep.welcome, width: 390)
        #expect(slide.changes == 0)
        slide.show(step: OnboardingStep.account, width: 390)
        #expect(slide.changes == 1)
        // A third of the width: in from the right, out to the left.
        #expect(slide.enter == 130)
        #expect(slide.exit == -130)
        // Drawn again at the same step, nothing moves.
        slide.show(step: OnboardingStep.account, width: 390)
        #expect(slide.changes == 1)
        // Back: the other way round.
        slide.show(step: OnboardingStep.welcome, width: 390)
        #expect(slide.changes == 2)
        #expect(slide.enter == -130)
        #expect(slide.exit == 130)
    }
}
