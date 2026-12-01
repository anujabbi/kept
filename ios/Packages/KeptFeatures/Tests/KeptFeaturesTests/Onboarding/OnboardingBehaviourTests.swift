// Port of feature/onboarding/OnboardingBehaviourTest.kt.

import KeptAccount
import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// What onboarding does when touched (#132). The steps are driven through `OnboardingFlow`, the
/// same transitions `OnboardingViewModel` applies.
///
/// The Android tests tap the drawn steps. Here the same taps go to the step built from the state
/// (`OnboardingDriver`): what a step shows is read from the values it draws (its rows, steppers,
/// sliders and buttons), a tap calls what the control calls, and sizes are read from a layout of
/// the step. The exceptions and permissions steps are the iPhone's pages, so their tests hold the
/// iPhone's cards and words.
@MainActor
struct OnboardingBehaviourTests {
    private func show(_ initial: OnboardingState = OnboardingState()) -> OnboardingDriver { OnboardingDriver(initial) }

    @Test func pickMyHabitsOpensStep1() throws {
        let flow = show()
        let welcome = try flow.welcome()
        #expect(OnboardingCopy.welcomeHeadline == "Habits first. Phone after.")
        #expect(OnboardingCopy.welcomeCaption == "This is Sprig. It grows every day you keep your promise.")
        #expect(OnboardingCopy.welcomeButton == "Pick my habits")
        welcome.onStart()
        // Sign in with Google is step 1 (#193); Skip goes on to the habits, step 2.
        _ = try flow.account()
        flow.tapSkip()
        _ = try flow.habits()
        #expect(OnboardingCopy.stepOf(HabitsStep.step) == "Step 2 of 7")
    }

    @Test func presetRowsToggleAndTheFooterCountsThem() throws {
        let flow = show(OnboardingFixtures.habits)
        #expect(try flow.habits().count == "1 daily habit · 1 weekly goal")
        #expect(try !flow.row("Practice").picked)
        try flow.tapRow("Practice")
        #expect(try flow.row("Practice").picked)
        #expect(try flow.habits().count == "2 daily habits · 1 weekly goal")
        for title in ["Exercise", "Read", "Practice"] { try flow.tapRow(title) }
        #expect(try flow.habits().count == "Pick at least one")
        #expect(try !flow.habits().s.canContinue)
        try flow.tapRow("Tidy room")
        #expect(try flow.habits().count == "1 daily habit")
        #expect(try flow.habits().s.canContinue)
    }

    @Test func addYourOwnOpensThePromiseOnSomethingElseAndCancelKeepsThePicks() throws {
        let flow = show(OnboardingFixtures.habits)
        try flow.tapRow("Study")
        try flow.tapAddOwn()
        let page = try flow.promise()
        // The activity is the text field, and Done waits for a name.
        #expect(page.model.typing)
        #expect(!page.canDone)
        page.cancel()
        _ = try flow.habits()
        #expect(flow.latest.chosen.map(\.title) == ["Exercise", "Read", "Study"])
    }

    @Test func somethingElseTypedInAddYourOwnIsAddedTickedWithThatName() throws {
        let flow = show(OnboardingFixtures.habits)
        try flow.tapAddOwn()
        let page = try flow.promise()
        page.model.onType("walk the dog")
        #expect(page.sentence == "I will walk the dog for 20 minutes, every day.")
        page.done()
        #expect(try flow.chip("Walk the dog") == "Walk the dog, every day. Change how often")
        let walk = try #require(flow.latest.chosen.first { $0.title == "Walk the dog" })
        #expect(flow.latest.chosen.filter { $0.title == "Walk the dog" }.count == 1)
        #expect(walk.targetValue == 20)
        #expect(walk.unit == "min")
        #expect(walk.iconKey == "run")
    }

    @Test func atTenHabitsTheLimitLineReplacesAddYourOwn() throws {
        let flow = show(OnboardingFixtures.habitsAtLimit)
        #expect(try flow.habits().limitLine == HabitLimits.limitReached)
        // "Add your own" is gone: a tap where it was opens nothing.
        try flow.tapAddOwn()
        #expect(flow.latest.promise == nil)
        #expect(try flow.habits().count == "10 daily habits · 1 weekly goal")
    }

    // How often (#205, #207), on the promise (#218) ---------------------------------------------

    /// The chip reads "Read, 3 days a week. Change how often": its cadence with the habit name.
    private func cadence(_ title: String, _ shown: String) -> String {
        "\(title), \(shown == "Every day" ? "every day" : noBreak(shown)). Change how often"
    }

    @Test func step1AsksWhatHabitsAndOnlyTickedRowsHaveAChip() throws {
        let flow = show(OnboardingFixtures.habits)
        #expect(OnboardingCopy.habitsTitle == "What habits will you keep?")
        #expect(try flow.chip("Read") == cadence("Read", "Every day"))
        #expect(try flow.chip("Exercise") == cadence("Exercise", "4 days a week"))
        for title in ["Practice", "Study", "Tidy room"] { #expect(try flow.chip(title) == nil) }
        try flow.tapRow("Practice")
        #expect(try flow.chip("Practice") == cadence("Practice", "Every day"))
        try flow.tapRow("Practice")
        #expect(try flow.chip("Practice") == nil)
    }

    @Test func theChipOpensThePromiseFilledInAndDoneSetsTheDays() throws {
        let flow = show(OnboardingFixtures.habits)
        try flow.tapChip("Exercise")
        #expect(try flow.promise().sentence == "I will exercise for 30 minutes, 4 days a week.")
        try flow.promise().cancel()
        try flow.tapChip("Read")
        let page = try flow.promise()
        #expect(page.sentence == "I will read 10 pages, every day.")
        page.pickDays(3)
        #expect(page.sentence == "I will read 10 pages, 3 days a week.")
        page.done()
        #expect(flow.latest.promise == nil)
        #expect(try flow.chip("Read") == cadence("Read", "3 days a week"))
        #expect(try flow.habits().count == "Set one habit to every day to continue.")
        try flow.setCadence("Read", nil)
        #expect(try flow.chip("Read") == cadence("Read", "Every day"))
        #expect(flow.latest.daysOf("Read") == nil)
    }

    @Test func aNewAmountShowsOnTheRowAndIsWhatIsSaved() throws {
        let flow = show(OnboardingFixtures.habits)
        try flow.tapChip("Read")
        let page = try flow.promise()
        page.pick(.amount, "20")
        page.done()
        #expect(flow.latest.chosen.first { $0.title == "Read" }?.targetValue == 20)
        #expect(try flow.row("Read").detail == "20 pages")
        #expect(flow.latest.dailyHabitRows(0).first { $0.title == "Read" }?.targetValue == 20)
    }

    @Test func withOnlyWeeklyHabitsContinueDoesNotAdvanceAndTheFooterSaysWhy() throws {
        let flow = show(OnboardingFixtures.habits)
        try flow.tapRow("Read")
        #expect(try flow.habits().count == "Set one habit to every day to continue.")
        #expect(try !flow.habits().s.canContinue)
        flow.tapNext()
        _ = try flow.habits()
        #expect(flow.latest.step == OnboardingStep.habits)
        // The screen's own Continue holds too, should a tap ever reach it.
        try flow.habits().onContinue()
        #expect(flow.latest.step == OnboardingStep.habits)
    }

    @Test func atThreeWeeklyGoalsTheWeeklyChoicesAreOffWithTheLimitLine() throws {
        let flow = show(OnboardingFixtures.habits)
        try flow.tapRow("Exercise")
        for title in ["Practice", "Study", "Tidy room"] { try flow.tapRow(title) }
        try flow.setCadence("Read", 2)
        try flow.setCadence("Practice", 2)
        try flow.setCadence("Study", 2)
        try flow.tapRow("Exercise")
        #expect(try flow.chip("Exercise") == cadence("Exercise", "Every day"))
        try flow.tapChip("Tidy room")
        let page = try flow.promise()
        page.open(.days)
        #expect(page.option(.days, "days_0")?.enabled == true)
        #expect(page.option(.days, "days_0")?.selected == true)
        for n in 1...6 { #expect(page.option(.days, "days_\(n)")?.enabled == false) }
        #expect(page.limits.line == WeeklyGoalCopy.limitReached)
        page.pickDays(2)
        #expect(page.sentence == "I will tidy room, every day.")
        // The list covers Done, as in the mockup; a tap on its blank closes it.
        page.open(.days)
        page.done()
        #expect(try flow.habits().count == "2 daily habits · 3 weekly goals")
    }

    @Test func aWeeklyHabitsOwnPromiseKeepsItsWeeklyChoicesAtThree() throws {
        let flow = show(OnboardingFixtures.habits)
        for title in ["Practice", "Study"] { try flow.tapRow(title) }
        try flow.setCadence("Practice", 2)
        try flow.setCadence("Study", 2)
        try flow.tapChip("Exercise")
        let page = try flow.promise()
        page.open(.days)
        #expect(page.option(.days, "days_6")?.enabled == true)
        #expect(page.limits.line == nil)
    }

    @Test func renamingAHabitOnItsPromiseReplacesItAndATakenNameCannotBeSaved() throws {
        let flow = show(OnboardingFixtures.habits)
        try flow.tapChip("Read")
        let page = try flow.promise()
        page.pick(.activity, "Exercise")
        #expect(!page.canDone)
        page.pick(.activity, "Study")
        #expect(page.sentence == "I will study for 45 minutes, every day.")
        page.done()
        #expect(flow.latest.chosen.map(\.title) == ["Exercise", "Study"])
        #expect(try flow.row("Study").picked)
        #expect(try !flow.row("Read").picked)
    }

    @Test func backFromALaterStepKeepsEveryPromise() throws {
        let flow = show(OnboardingFixtures.habits)
        try flow.setCadence("Read", 3)
        try flow.setCadence("Exercise", nil)
        try flow.tapChip("Read")
        let page = try flow.promise()
        page.pick(.amount, "30")
        page.done()
        flow.tapNext()
        _ = try flow.lockWindow()
        flow.tapNext()
        _ = try flow.shutdown()
        for _ in 0..<2 { flow.tapBack() }
        #expect(try flow.chip("Read") == cadence("Read", "3 days a week"))
        #expect(try flow.chip("Exercise") == cadence("Exercise", "Every day"))
        try flow.tapChip("Read")
        #expect(try flow.promise().sentence == "I will read 30 pages, 3 days a week.")
    }

    /// VoiceOver reads the chip's cadence with the habit name, and it is a 48pt button, at font 1 and 2.
    @Test func theChipReadsItsCadenceWithTheHabitNameAtFont1And2() throws {
        let flow = show(OnboardingFixtures.habits)
        for f in [1.0, 2.0] {
            for (title, said) in [("Exercise", "Exercise, \(noBreak("4 days a week")). Change how often"), ("Read", "Read, every day. Change how often")] {
                let row = try flow.row(title)
                #expect(row.chipDescription == said)
                // The chip as the row draws it: a button of its own (it is given the tap), 48pt or more each way.
                let label = try #require(row.chip)
                let size = try renderedSize(CadenceChip(label: label, tag: row.chipTag, onClick: {}, description: row.chipDescription), fontScale: f)
                #expect(size.height >= 47.9, "\(title) chip at font \(f) is \(size.height)pt tall")
                #expect(size.width >= 47.9, "\(title) chip at font \(f) is \(size.width)pt wide")
            }
        }
    }

    @Test func theLastPageHasTheWeeklyRowOnlyWithAWeeklyGoal() {
        let weekly = ReadyStep.rules(hasWeeklyGoal: true).first { $0.tag == "ready_weekly" }
        #expect(weekly?.text == "Weekly goals lock only when you'd fall behind. On other days you can skip them.")
        #expect(!ReadyStep.rules(hasWeeklyGoal: false).contains { $0.tag == "ready_weekly" })
    }

    @Test func theSteppersMoveIn30MinuteStepsAndTheSentenceFollows() throws {
        let flow = show(OnboardingState(step: OnboardingStep.lockWindow))
        #expect(try flow.lockWindow().from.value == noBreak("7:00 am"))
        try flow.tapStepper(\.from, .later)
        #expect(try flow.lockWindow().from.value == noBreak("7:30 am"))
        #expect(LockWindowStep.sentence(flow.latest.window).text.contains("From \(noBreak("7:30 am")),"))
        try flow.tapStepper(\.due, .later)
        #expect(try flow.lockWindow().due.value == noBreak("9:30 pm"))
        #expect(LockWindowStep.sentence(flow.latest.window).text.contains("not done by \(noBreak("9:30 pm")),"))
        #expect(flow.latest.window == LockWindowRules.Window(fromMinute: 7 * 60 + 30, dueMinute: 21 * 60 + 30))
    }

    @Test func theBandMovesWithTheWindow() throws {
        let flow = show(OnboardingState(step: OnboardingStep.lockWindow))
        func band() throws -> CGRect {
            let step = try flow.lockWindow()
            return try Tags.layout { step }.frame("lock_band")
        }
        let before = try band()
        try flow.tapStepper(\.from, .later)
        let after = try band()
        #expect(after.minX > before.minX, "the band's start moved right")
        #expect(after.width < before.width, "the band got shorter")
    }

    @Test func giveUpStopsTwoHoursAfterTheStart() throws {
        let flow = show(OnboardingState(step: OnboardingStep.lockWindow, window: LockWindowRules.Window(fromMinute: 19 * 60, dueMinute: 22 * 60)))
        try flow.tapStepper(\.due, .earlier)
        try flow.tapStepper(\.due, .earlier)
        #expect(try flow.lockWindow().due.value == noBreak("9:00 pm"))
        #expect(try flow.lockWindow().due.earlier == nil)
        #expect(try flow.lockWindow().from.later == nil)
        #expect(try flow.lockWindow().from.earlier != nil)
    }

    @Test func theStartStopsAt6AmAndGiveUpAt1130Pm() throws {
        let flow = show(OnboardingState(step: OnboardingStep.lockWindow, window: LockWindowRules.Window(fromMinute: 6 * 60 + 30, dueMinute: 23 * 60)))
        try flow.tapStepper(\.from, .earlier)
        #expect(try flow.lockWindow().from.value == noBreak("6:00 am"))
        #expect(try flow.lockWindow().from.earlier == nil)
        try flow.tapStepper(\.due, .later)
        #expect(try flow.lockWindow().due.value == noBreak("11:30 pm"))
        #expect(try flow.lockWindow().due.later == nil)
    }

    @Test func backFromTheShutdownStepAndForwardAgainKeepsEveryChoiceAndBothTimes() throws {
        let flow = show(OnboardingFixtures.habits)
        try flow.tapRow("Tidy room")
        flow.tapNext()
        try flow.tapStepper(\.due, .earlier)
        flow.tapNext()
        try flow.slide(\.from, 16)
        try flow.slide(\.until, 12)
        flow.tapBack()
        #expect(try plain(flow.lockWindow().due.value) == "8:30 pm")
        flow.tapBack()
        #expect(try flow.row("Tidy room").picked)
        #expect(try flow.habits().count == "2 daily habits · 1 weekly goal")
        flow.tapNext()
        #expect(try plain(flow.lockWindow().due.value) == "8:30 pm")
        flow.tapNext()
        #expect(try plain(flow.shutdown().from.time) == "Midnight")
        #expect(try plain(flow.shutdown().until.time) == "8:00 am")
        flow.tapBack()
        flow.tapBack()
        flow.tapBack()
        _ = try flow.account()
        flow.tapBack()
        _ = try flow.welcome()
        #expect(flow.latest.chosen.count == 3)
    }

    // Shutdown time (#164, #218) ---------------------------------------------------------------

    private func sentence(_ flow: OnboardingDriver) -> String {
        plain(ShutdownStep.sentence(flow.latest.shutdown).map(\.0).joined())
    }

    @Test func theOrderIsHabitsThenTheLockThenShutdownWithSprigsLine() throws {
        let flow = show(OnboardingFixtures.habits)
        flow.tapNext()
        _ = try flow.lockWindow()
        #expect(OnboardingCopy.stepOf(LockWindowStep.step) == "Step 3 of 7")
        flow.tapNext()
        _ = try flow.shutdown()
        #expect(OnboardingCopy.stepOf(ShutdownStep.step) == "Step 4 of 7")
        #expect(OnboardingCopy.shutdownTitle == "Pick a shutdown time")
        #expect(OnboardingCopy.shutdownLine == "Sprig highly recommends a shutdown time, so your phone doesn't eat into your sleep.")
        // The line it replaced is nowhere on the step.
        let old = "A shutdown time helps you stop doomscrolling at night."
        #expect(![OnboardingCopy.shutdownTitle, OnboardingCopy.shutdownLine, sentence(flow)].contains(old))
    }

    /// The sentence ends with the iPhone's words (`IPhoneCopy.nightSentenceEnd`) where Android's
    /// reads "Phone, messages and maps still work."
    @Test func theSlidersStartAt11PmAnd7AmAndTheSentenceFollowsThem() throws {
        let flow = show(OnboardingState(step: OnboardingStep.shutdown))
        #expect(try plain(flow.shutdown().from.time) == "11:00 pm")
        #expect(try plain(flow.shutdown().until.time) == "7:00 am")
        #expect(sentence(flow) == "From 11:00 pm to 7:00 am, apps stay locked. Phone calls still work.")
        try flow.slide(\.from, 13)
        #expect(try plain(flow.shutdown().from.time) == "11:15 pm")
        try flow.slide(\.until, 9)
        #expect(try plain(flow.shutdown().until.time) == "7:15 am")
        #expect(sentence(flow) == "From 11:15 pm to 7:15 am, apps stay locked. Phone calls still work.")
        try flow.slide(\.from, 0)
        #expect(try plain(flow.shutdown().from.time) == "8:00 pm")
        try flow.slide(\.from, NightSliders.fromSteps)
        #expect(try plain(flow.shutdown().from.time) == "2:00 am")
        try flow.slide(\.until, 0)
        #expect(try plain(flow.shutdown().until.time) == "5:00 am")
        try flow.slide(\.until, NightSliders.untilSteps)
        #expect(try plain(flow.shutdown().until.time) == "10:00 am")
    }

    @Test func continueSavesTheSliderTimesAndSkipSavesNoNightLockdown() throws {
        let flow = show(OnboardingState(step: OnboardingStep.shutdown))
        try flow.slide(\.from, 8)
        #expect(OnboardingCopy.continue == "Continue")
        flow.tapNext()
        #expect(flow.latest.step == OnboardingStep.shutdown + 1)
        #expect(flow.latest.shutdown == NightSetting(enabled: true, fromMinute: 22 * 60, untilMinute: 7 * 60))
        let on = Settings().onboardingShutdown(flow.latest.shutdown)
        #expect(on.nightLockEnabled)
        #expect(on.nightFromMinute == 22 * 60)
        #expect(on.nightUntilMinute == 7 * 60)
    }

    @Test func skipSavesNoNightLockdownAndKeepsTheTimesForBack() throws {
        let flow = show(OnboardingState(step: OnboardingStep.shutdown))
        try flow.slide(\.from, 8)
        #expect(OnboardingCopy.skip == "Skip")
        flow.tapSkip()
        #expect(flow.latest.shutdown.enabled == false)
        #expect(flow.latest.shutdown.fromMinute == 22 * 60)
        #expect(Settings().onboardingShutdown(flow.latest.shutdown).nightLockEnabled == false)
    }

    /// The existing accessibility check (`PartsBehaviourTest`): 48 × 48pt and something VoiceOver reads.
    @Test func theSlidersContinueAndSkipAreAccessibleAtFont1And2() throws {
        let step = ShutdownStep(night: NightSetting(enabled: true), onFrom: { _ in }, onUntil: { _ in }, onBack: {}, onContinue: {}, onSkip: {})
        for f in [1.0, 2.0] {
            let tags = Tags.layout(fontScale: f) { step }
            for tag in ["onboarding_next", "onboarding_skip"] {
                let frame = try tags.frame(tag)
                #expect(frame.width >= 47.9, "\(tag) at font \(f) is \(frame.width)pt wide")
                #expect(frame.height >= 47.9, "\(tag) at font \(f) is \(frame.height)pt tall")
            }
            // A slider on its own, as the step draws it: 48pt of track over its labels.
            for slider in [step.from, step.until] {
                let size = try renderedSize(
                    TimeSlider(index: slider.index, steps: slider.steps, label: slider.label, valueText: slider.time, labels: slider.labels, onChange: { _ in }, tag: "\(slider.tag)_slider"),
                    fontScale: f, width: 300
                )
                #expect(size.width >= 47.9 && size.height >= 47.9, "\(slider.tag)_slider at font \(f) is \(size)")
            }
        }
        // What VoiceOver reads: the slider's name, and its time as the value.
        #expect(step.from.label == "Shutdown at")
        #expect(plain(step.from.time) == "11:00 pm")
        #expect(plain(step.until.time) == "7:00 am")
        #expect(!step.until.label.isEmpty)
    }

    // Sign in with Google (#193) -----------------------------------------------------------------

    /// Owner decision 2026-11-25: the first screen after the welcome.
    @Test func theSignInStepIsStep1RightAfterTheWelcome() throws {
        let flow = show()
        try flow.welcome().onStart()
        let step = try flow.account()
        #expect(OnboardingCopy.stepOf(AccountStep.step) == "Step 1 of 7")
        #expect(AccountCopy.stepTitle == "Sign in with Google")
        #expect(step.buttons.contains(.google(busy: false, enabled: true)))
        #expect(AccountCopy.signIn == "Sign in with Google")
        #expect(step.buttons.contains(.skip))
        #expect(OnboardingCopy.skip == "Skip")
        #expect(step.errorLine == nil)
    }

    @Test func skipGoesToTheHabitsAndNeverAsksTheAccountLayer() throws {
        let flow = show(OnboardingState(step: OnboardingStep.account))
        flow.tapSkip()
        _ = try flow.habits()
        #expect(flow.latest.step == OnboardingStep.habits)
        #expect(flow.signInCalls == 0)
    }

    @Test func aSuccessfulSignInGoesOnToTheHabits() throws {
        let flow = show(OnboardingState(step: OnboardingStep.account))
        flow.signInAnswer = .success
        try flow.tapSignIn()
        _ = try flow.habits()
        #expect(flow.signInCalls == 1)
        #expect(flow.latest.signIn == .idle)
    }

    @Test func cancellingTheSheetStaysOnTheStepWithAShortLineAndSkip() throws {
        let flow = show(OnboardingState(step: OnboardingStep.account))
        flow.signInAnswer = .cancelled
        try flow.tapSignIn()
        let step = try flow.account()
        #expect(step.errorLine == "Sign-in cancelled.")
        #expect(step.buttons.contains(.google(busy: false, enabled: true)))
        #expect(step.buttons.contains(.skip))
        flow.tapSkip()
        _ = try flow.habits()
        #expect(flow.latest.signIn == .idle)
    }

    @Test func noConnectionSaysCheckYourConnectionAndCanBeTriedAgain() throws {
        let flow = show(OnboardingState(step: OnboardingStep.account))
        flow.signInAnswer = .failed(cause: ConnectionFailure(message: "offline"))
        try flow.tapSignIn()
        #expect(try flow.account().errorLine == "Couldn't sign in. Check your connection and try again.")
        flow.signInAnswer = .success
        try flow.tapSignIn()
        _ = try flow.habits()
        #expect(flow.signInCalls == 2)
    }

    /// A server or setup failure is not blamed on the connection (#193, owner-reported).
    @Test func anyOtherFailureDoesNotBlameTheConnection() throws {
        let flow = show(OnboardingState(step: OnboardingStep.account))
        flow.signInAnswer = .failed(cause: AccountFailure(message: "401 invalid api key"))
        try flow.tapSignIn()
        let step = try flow.account()
        #expect(step.errorLine == "Couldn't sign in. Try again in a moment.")
        #expect(step.buttons.contains(.skip))
    }

    @Test func whileSigningInTheButtonWaits() {
        let step = AccountStep(signIn: .busy, signedInAs: nil, onSignIn: {}, onBack: {}, onContinue: {}, onSkip: {})
        // Google's button is off and reads "Signing in…" (`GoogleSignInButton(busy:)`).
        #expect(step.buttons.contains(.google(busy: true, enabled: false)))
        #expect(AccountCopy.signingIn == "Signing in…")
    }

    @Test func signedInAlreadyTheStepSaysWhoAndContinues() {
        var continued = 0
        let step = AccountStep(signIn: .idle, signedInAs: "sam@example.com", onSignIn: {}, onBack: {}, onContinue: { continued += 1 }, onSkip: {})
        #expect(step.signedInLine == "Signed in as sam@example.com")
        #expect(step.buttons == [.continue])
        #expect(OnboardingCopy.continue == "Continue")
        step.onContinue()
        #expect(continued == 1)
    }

    /// The existing accessibility check: 48 × 48pt and something VoiceOver reads, at font 1 and 2.
    @Test func signInAndSkipAreAccessibleAtFont1And2() throws {
        let step = AccountStep(signIn: .idle, signedInAs: nil, onSignIn: {}, onBack: {}, onContinue: {}, onSkip: {})
        for f in [1.0, 2.0] {
            let tags = Tags.layout(fontScale: f) { step }
            for tag in ["account_sign_in", "account_sign_in_apple", "onboarding_skip"] {
                let frame = try tags.frame(tag)
                #expect(frame.height >= 47.9, "\(tag) at font \(f) is \(frame.height)pt tall")
                #expect(frame.width >= 47.9, "\(tag) at font \(f) is \(frame.width)pt wide")
            }
        }
    }

    // Permissions -----------------------------------------------------------------------------

    private func cards(_ granted: (PermissionKind) -> Bool) -> [PermissionCardInfo] {
        PermissionsContent.cards(kinds: OnboardingFixtures.onboardingKinds, granted: granted)
    }

    private func missing(_ granted: (PermissionKind) -> Bool) -> [PermissionKind] {
        RequiredPermissions.missing(kinds: RequiredPermissions.onboardingGate, granted: granted)
    }

    @Test func aMissingRequiredPermissionChangesContinueAndShowsTheRedLine() {
        let granted = OnboardingFixtures.oneRequiredMissing
        var continued = 0
        let page = PermissionsContent(mode: .onboarding, kinds: OnboardingFixtures.onboardingKinds, granted: granted, onGrant: { _ in }, onBack: {}, onContinue: { continued += 1 })
        #expect(RequiredPermissions.continueLabel(missing(granted)) == "Continue without the lock")
        // The button stays on: it only reads differently.
        page.onContinue()
        #expect(continued == 1)
        #expect(RequiredPermissions.onboardingWarning(missing(granted)) == "Without Screen Time access nothing locks and days won't count. You can grant it later in Settings.")
        let tags = Dictionary(uniqueKeysWithValues: cards(granted).map { ($0.kind, $0.tag) })
        #expect(tags[.screenTime] == "Required")
        #expect(tags[.notifications] == "On")
        #expect(tags[.camera] == "For photo habits")
    }

    @Test func allGrantedReadsContinueWithNoRedLineAndNoGrantButtons() {
        let granted = OnboardingFixtures.allGranted
        #expect(RequiredPermissions.continueLabel(missing(granted)) == "Continue")
        #expect(RequiredPermissions.onboardingWarning(missing(granted)) == nil)
        // A granted card shows its check in place of Grant.
        #expect(cards(granted).map(\.kind) == [.screenTime, .notifications, .camera])
        let ungranted = cards(granted).filter { !$0.granted }
        #expect(ungranted.isEmpty)
    }

    @Test func grantAsksForThatPermissionAndTheCardUpdatesOnReturn() async {
        let perms = SettingsFakePermissions(granted: [.notifications])
        let kinds = OnboardingFixtures.onboardingKinds
        let states = PermissionStates()
        await states.refresh(perms: perms, kinds: kinds)
        #expect(!states.granted(.screenTime))
        var answers: [(PermissionKind, Bool)] = []
        await states.grant(.screenTime, perms: perms, kinds: kinds) { answers.append(($0, $1)) }
        #expect(perms.requests == [.screenTime])
        // Coming back from the system's question re-reads the grants.
        #expect(states.granted(.screenTime))
        #expect(answers.map(\.0) == [.screenTime])
        #expect(answers.map(\.1) == [true])
        #expect(cards(states.granted).first { $0.kind == .screenTime }?.tag == "On")
        #expect(RequiredPermissions.continueLabel(missing(states.granted)) == "Continue")
    }

    // Exceptions ------------------------------------------------------------------------------

    // `exception_rows_toggle_and_the_count_follows` and `search_narrows_the_list` test Android's
    // list of installed apps, each with a switch, under a search field. An iPhone cannot list its
    // apps: the step is one button that opens Apple's picker (`ExceptionsBody`), so neither test has
    // anything to drive here. What the iPhone step shows for a number of exceptions is held in
    // `SettingsViewModelTests`.
}
