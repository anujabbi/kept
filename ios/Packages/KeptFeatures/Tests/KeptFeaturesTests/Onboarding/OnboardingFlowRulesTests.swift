// Port of feature/onboarding/OnboardingFlowRulesTest.kt.

import KeptAccount
import KeptCore
import KeptUI
import Testing
@testable import KeptFeatures

/// The state behind every onboarding tap (#132), as `OnboardingViewModel` applies it.
struct OnboardingFlowRulesTests {
    private func custom(_ i: Int) -> HabitTemplate {
        HabitTemplate(title: "Custom \(i)", iconKey: "write", proofType: .manual, targetValue: 5, unit: "min")
    }

    /// "Add your own", typed `name`, 5 minutes, Done, then the cheer ends.
    private func addOwn(_ s: OnboardingState, _ name: String) -> OnboardingState {
        let open = OnboardingFlow.openAddHabit(s)
        return OnboardingFlow.closePromise(OnboardingFlow.promiseDone(s: open, d: PromiseDraft(activity: name, target: 5, unit: "min", custom: true)))
    }

    /// `title`'s promise set to `days` (nil for every day), Done, then the cheer ends.
    private func setDays(_ s: OnboardingState, _ title: String, _ days: Int?) throws -> OnboardingState {
        let open = OnboardingFlow.openPromise(s: s, title: title)
        let draft = try #require(open.promise).draft
        return OnboardingFlow.closePromise(OnboardingFlow.promiseDone(s: open, d: draft.withDays(days)))
    }

    @Test func nextStopsAtStep7AndBackStopsAtTheWelcomeScreen() {
        var s = OnboardingState()
        for _ in 0..<9 { s = OnboardingFlow.next(s) }
        #expect(s.step == OnboardingStep.ready)
        #expect(s.step == 7)
        for _ in 0..<9 { s = OnboardingFlow.back(s) }
        #expect(s.step == OnboardingStep.welcome)
    }

    @Test func backFromAnyStepKeepsEveryChoice() {
        var s = OnboardingState(step: OnboardingStep.habits)
        s = OnboardingFlow.toggle(s: s, t: HabitTemplates.list[0]) // Exercise off
        s = OnboardingFlow.toggle(s: s, t: HabitTemplates.list[4]) // Tidy room on
        s = OnboardingFlow.next(s)
        s = OnboardingFlow.setWindow(s: s, w: LockWindowRules.Window(fromMinute: 8 * 60, dueMinute: 20 * 60))
        s = OnboardingFlow.next(s)
        s = OnboardingFlow.pickShutdownFrom(s: s, minute: 22 * 60)
        s = OnboardingFlow.pickShutdownUntil(s: s, minute: 6 * 60 + 45)
        let chosen = s.chosen
        let window = s.window
        s = OnboardingFlow.continueShutdown(s)
        for _ in 0..<2 { s = OnboardingFlow.next(s) }
        #expect(s.step == OnboardingStep.ready)
        for _ in 0..<7 {
            s = OnboardingFlow.back(s)
            #expect(s.chosen == chosen)
            #expect(s.shutdown == NightSetting(enabled: true, fromMinute: 22 * 60, untilMinute: 6 * 60 + 45))
            #expect(s.window == window)
            #expect(s.windowTouched)
        }
        #expect(s.chosen.map(\.title) == ["Read", "Tidy room"])
    }

    @Test func aSavedHabitIsAddedPickedAndThePageCloses() {
        let s = addOwn(OnboardingState(step: OnboardingStep.habits), "Custom 1")
        #expect(s.promise == nil)
        #expect(s.chosen.map(\.title) == ["Exercise", "Read", "Custom 1"])
        // Toggling it off removes it, like a preset.
        #expect(OnboardingFlow.toggle(s: s, t: custom(1)).chosen.map(\.title) == ["Exercise", "Read"])
    }

    @Test func theTenHabitLimitCountsEveryDayHabitsOnly() throws {
        var s = OnboardingState()
        for t in HabitTemplates.list.dropFirst(2) { s = OnboardingFlow.toggle(s: s, t: t) }
        for i in 1...6 { s = addOwn(s, "Custom \(i)") }
        // Read, Practice, Study, Tidy room and six of their own every day; Exercise is weekly.
        #expect(s.daily.count == HabitLimits.maxHabits)
        #expect(s.weekly.map(\.title) == ["Exercise"])
        #expect(s.atLimit)
        #expect(OnboardingFlow.openAddHabit(s) == s)
        // At the daily limit a weekly habit cannot switch to every day, but it can tick on as weekly.
        let open = OnboardingFlow.openPromise(s: s, title: "Exercise")
        #expect(!open.promiseLimits.everyDay)
        #expect(open.promiseLimits.line == HabitLimits.limitReached)
        #expect(OnboardingFlow.promiseDone(s: open, d: try #require(open.promise).draft.withDays(nil)).daysOf("Exercise") == 4)
        let offOn = OnboardingFlow.toggle(s: OnboardingFlow.toggle(s: s, t: HabitTemplates.list[0]), t: HabitTemplates.list[0])
        #expect(offOn.daysOf("Exercise") == 4)
        // Unpicking one makes room again.
        let fewer = OnboardingFlow.toggle(s: s, t: HabitTemplates.list[1])
        #expect(!fewer.atLimit)
        #expect(OnboardingFlow.openAddHabit(fewer).promise != nil)
    }

    // How often (#205) ---------------------------------------------------------------------------

    @Test func theHabitsStepOpensWithExerciseAt4DaysAWeekAndReadEveryDay() {
        let s = OnboardingState()
        #expect(s.daysOf("Exercise") == 4)
        #expect(s.daysOf("Read") == nil)
        #expect(s.daily.map(\.title) == ["Read"])
        #expect(s.canContinue)
    }

    @Test func untickingDropsTheCadenceAndTickingAgainAppliesTheDefault() throws {
        var s = OnboardingState(step: OnboardingStep.habits)
        s = try setDays(s, "Read", 2)
        #expect(s.daysOf("Read") == 2)
        s = OnboardingFlow.toggle(s: s, t: HabitTemplates.list[1])
        #expect(s.daysOf("Read") == nil)
        #expect(s.weeklyDays["Read"] == nil)
        s = OnboardingFlow.toggle(s: s, t: HabitTemplates.list[1])
        #expect(s.daysOf("Read") == nil)
        s = OnboardingFlow.toggle(s: OnboardingFlow.toggle(s: s, t: HabitTemplates.list[0]), t: HabitTemplates.list[0])
        #expect(s.daysOf("Exercise") == 4)
    }

    @Test func withOnlyWeeklyHabitsContinueDoesNotAdvance() {
        var s = OnboardingState(step: OnboardingStep.habits)
        s = OnboardingFlow.toggle(s: s, t: HabitTemplates.list[1]) // Read off; Exercise is weekly
        #expect(!s.canContinue)
        #expect(OnboardingFlow.next(s) == s)
    }

    @Test func aFourthHabitCannotBeWeeklyAndExerciseTickedFourthIsEveryDay() throws {
        var s = OnboardingState(step: OnboardingStep.habits)
        s = OnboardingFlow.toggle(s: s, t: HabitTemplates.list[0]) // Exercise off
        for title in ["Practice", "Study"] { s = OnboardingFlow.toggle(s: s, t: try #require(HabitTemplates.list.first { $0.title == title })) }
        for title in ["Read", "Practice", "Study"] { s = try setDays(s, title, 3) }
        #expect(s.weekly.count == 3)
        s = OnboardingFlow.toggle(s: s, t: HabitTemplates.list[0])
        #expect(s.daysOf("Exercise") == nil)
        let open = OnboardingFlow.openPromise(s: s, title: "Exercise")
        #expect(!open.promiseLimits.weekly)
        #expect(OnboardingFlow.promiseDone(s: open, d: try #require(open.promise).draft.withDays(2)).daysOf("Exercise") == nil, "a weekly choice is refused")
        // A weekly habit's own promise can still change its days.
        #expect(OnboardingFlow.openPromise(s: s, title: "Read").promiseLimits.weekly)
    }

    @Test func aPromiseRenamesItsHabitKeepsAPresetsIconAndRefusesANameAlreadyTicked() throws {
        let open = OnboardingFlow.openPromise(s: OnboardingState(step: OnboardingStep.habits), title: "Read")
        let draft = try #require(open.promise).draft
        let taken = OnboardingFlow.promiseDone(s: open, d: draft.pick(PromiseRules.presets[0]))
        #expect(taken == open)
        let s = OnboardingFlow.closePromise(OnboardingFlow.promiseDone(s: open, d: PromiseDraft(activity: "Swim", target: 20, unit: "min", custom: true)))
        #expect(s.chosen.map(\.title) == ["Exercise", "Swim"])
        #expect(s.chosen[1].iconKey == "run")
        #expect(OnboardingFlow.promiseDone(s: open, d: draft.withTarget(20)).chosen[1].iconKey == "book")
    }

    /// #193: an answer from the account sheet that lands after Back must not move the person on.
    @Test func aSignInAnswerAfterGoingBackClearsTheButtonAndStaysPut() {
        let waiting = OnboardingFlow.startSignIn(OnboardingState(step: OnboardingStep.account))
        let back = OnboardingFlow.back(waiting)
        let after = OnboardingFlow.signInFinished(s: back, r: .success)
        #expect(after.step == OnboardingStep.welcome)
        #expect(after.signIn == .idle)
        #expect(OnboardingFlow.signInFinished(s: waiting, r: .success).step == OnboardingStep.habits)
    }

    @Test func backClosesThePromiseBeforeItMovesAStep() {
        let open = OnboardingFlow.openPromise(s: OnboardingState(step: OnboardingStep.habits), title: "Exercise")
        #expect(OnboardingFlow.back(open).step == OnboardingStep.habits)
        #expect(OnboardingFlow.back(open).promise == nil)
        #expect(OnboardingFlow.back(open).daysOf("Exercise") == 4)
    }

    @Test func backFromAnyStepKeepsEveryCadence() throws {
        var s = OnboardingState(step: OnboardingStep.habits)
        s = try setDays(s, "Read", 3)
        s = OnboardingFlow.toggle(s: s, t: HabitTemplates.list[2])
        let weekly = s.weeklyDays
        for _ in 0..<5 { s = OnboardingFlow.next(s) }
        #expect(s.step == OnboardingStep.ready)
        for _ in 0..<5 {
            s = OnboardingFlow.back(s)
            #expect(s.weeklyDays == weekly)
        }
        #expect(s.step == OnboardingStep.habits)
        #expect(s.daysOf("Read") == 3)
        #expect(s.daysOf("Exercise") == 4)
    }

    @Test func theWindowCountsAsTouchedOnlyOnceItIsMoved() {
        let s = OnboardingState()
        #expect(!s.windowTouched)
        #expect(s.window == LockWindowRules.Window(fromMinute: 7 * 60, dueMinute: 21 * 60))
        #expect(OnboardingFlow.setWindow(s: s, w: LockWindowRules.fromLater(s.window)).windowTouched)
    }
}
