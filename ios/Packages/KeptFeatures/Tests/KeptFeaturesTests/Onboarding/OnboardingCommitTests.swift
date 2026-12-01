// Port of feature/onboarding/OnboardingCommitTest.kt.

import KeptCore
import KeptData
import Testing
@testable import KeptFeatures

/// What onboarding writes to `Settings` on the way through and on finish. The break length is
/// never asked for (issue #37). The lock window step (#132) writes the window only when the person
/// moved it; otherwise the stored window, the defaults on a fresh install, stays as it was.
struct OnboardingCommitTests {
    private let today = LocalDate.of(2026, 10, 1)

    /// The debug seed path, or a user who changed Settings before re-running onboarding.
    private let tuned = Settings(lockFromMinute: 6 * 60, dueMinute: 22 * 60 + 15, breakDurationMin: 60)

    @Test func finishingMarksOnboardingDoneAtTheLastOfSevenSteps() {
        let after = Settings().onboardingFinished(today)
        #expect(after.onboardingDone)
        #expect(onboardingSteps == 7)
        #expect(OnboardingStep.ready == 7)
        #expect(
            [OnboardingStep.account, OnboardingStep.habits, OnboardingStep.lockWindow, OnboardingStep.shutdown, exceptionsStep, permissionsStep, OnboardingStep.ready]
                == [1, 2, 3, 4, 5, 6, 7]
        )
        #expect(exceptionsStep == OnboardingStep.exceptions)
        #expect(permissionsStep == OnboardingStep.permissions)
        #expect(after.onboardingStep == onboardingSteps)
    }

    @Test func anUntouchedLockWindowStepWritesNothing() {
        let after = tuned.onboardingLockWindow(nil).onboardingFinished(today)
        #expect(after.lockFromMinute == 6 * 60)
        #expect(after.dueMinute == 22 * 60 + 15)
    }

    @Test func aMovedLockWindowIsWrittenOnFinishAndNothingElseChanges() {
        let after = tuned.onboardingLockWindow(LockWindowRules.Window(fromMinute: 8 * 60, dueMinute: 20 * 60 + 30)).onboardingFinished(today)
        #expect(after.lockFromMinute == 8 * 60)
        #expect(after.dueMinute == 20 * 60 + 30)
        #expect(after.breakDurationMin == 60)
        #expect(after.onboardingDone)
    }

    // Shutdown time (#164, #218) --------------------------------------------------------------

    private func night(_ from: Int, _ until: Int, on: Bool = true) -> NightSetting {
        NightSetting(enabled: on, fromMinute: from, untilMinute: until)
    }

    @Test func continueTurnsNightLockdownOnAtBothSliderTimes() {
        let after = Settings().onboardingShutdown(night(23 * 60, 7 * 60 + 30)).onboardingFinished(today)
        #expect(after.nightLockEnabled)
        #expect(after.nightFromMinute == 1380)
        #expect(after.nightUntilMinute == 450)
    }

    @Test func skipStoresNightLockdownOff() {
        #expect(!Settings().onboardingShutdown(night(23 * 60, 7 * 60, on: false)).onboardingFinished(today).nightLockEnabled)
        #expect(!Settings(nightLockEnabled: true).onboardingShutdown(night(23 * 60, 7 * 60, on: false)).nightLockEnabled)
    }

    @Test func theShutdownAnswerChangesNothingButNightLockdown() {
        var on = tuned
        on.nightLockEnabled = true
        on.nightFromMinute = 0
        on.nightUntilMinute = 420
        #expect(tuned.onboardingShutdown(night(0, 420)) == on)
        #expect(tuned.onboardingShutdown(night(0, 420, on: false)) == tuned)
    }

    /// Leaving the habits step writes the draft; night lockdown is not part of it.
    @Test func theDraftNeverTouchesNightLockdown() {
        let draft = Settings().onboardingDraft(today)
        #expect(!draft.nightLockEnabled)
        #expect(draft.nightFromMinute == Settings().nightFromMinute)
        #expect(draft.nightUntilMinute == Settings().nightUntilMinute)
    }

    @Test func theDraftSetsFirstUseDateOnceAndNeverMovesIt() {
        let first = Settings().onboardingDraft(today)
        #expect(first.firstUseDate == today)
        #expect(!first.onboardingDone)
        let later = first.onboardingDraft(today.plusDays(3))
        #expect(later.firstUseDate == today)
        #expect(later.onboardingFinished(today.plusDays(3)).firstUseDate == today)
    }

    /// "Start today" is the only thing that arms the first-landing card on Home (issue #41).
    @Test func finishingArmsTheFirstLandingCard() {
        #expect(!Settings().firstLandingPending)
        #expect(Settings().onboardingFinished(today).firstLandingPending)
        #expect(!Settings().onboardingDraft(today).firstLandingPending)
    }
}
