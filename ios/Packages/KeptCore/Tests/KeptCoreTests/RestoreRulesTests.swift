import Testing
@testable import KeptCore

/// Where KEPT opens after a backup may have brought its data back (#319), and the copy's branches.
struct RestoreRulesTests {
    @Test func anUpdateFrom23OpensHomeWithoutAsking() {
        // No restore ran, so nothing is pending, however much data there is.
        #expect(RestoreRules.startScreen(restorePending: false, hasData: true, onboardingDone: true) == .home)
    }

    @Test func aFreshInstallOpensOnboarding() {
        #expect(RestoreRules.startScreen(restorePending: false, hasData: false, onboardingDone: false) == .onboarding)
    }

    @Test func aRestoreWithDataAsksFirst() {
        #expect(RestoreRules.startScreen(restorePending: true, hasData: true, onboardingDone: true) == .restore)
        #expect(RestoreRules.startScreen(restorePending: true, hasData: true, onboardingDone: false) == .restore)
    }

    @Test func aRestoreWithNothingInItOpensOnboardingWithoutAsking() {
        #expect(RestoreRules.startScreen(restorePending: true, hasData: false, onboardingDone: false) == .onboarding)
    }

    @Test func onceChosenItOpensAsUsual() {
        #expect(RestoreRules.startScreen(restorePending: false, hasData: true, onboardingDone: true) == .home)
        #expect(RestoreRules.startScreen(restorePending: false, hasData: true, onboardingDone: false) == .onboarding)
    }

    @Test func dataIsAnActiveHabitOrAFinishedOnboarding() {
        #expect(RestoreRules.hasData(activeHabits: 2, onboardingDone: false))
        #expect(RestoreRules.hasData(activeHabits: 0, onboardingDone: true))
        #expect(!RestoreRules.hasData(activeHabits: 0, onboardingDone: false))
    }

    @Test func restoreLandsWhereThePersonLeftOff() {
        #expect(RestoreRules.afterRestore(true) == .home)
        #expect(RestoreRules.afterRestore(false) == .onboarding)
    }

    @Test func oneHabitIsSingular() {
        #expect(RestoreCopy.habits(1) == "1 habit")
        #expect(RestoreCopy.habits(2) == "2 habits")
        #expect(RestoreCopy.habits(0) == "No habits")
    }

    @Test func noStreakSaysSo() {
        #expect(RestoreCopy.streak(0) == "No streak right now")
        #expect(RestoreCopy.streak(1) == "1 day streak")
        #expect(RestoreCopy.streak(12) == "12 day streak")
    }

    @Test func theSprigClauseOnlyWhenThereAreSprigs() {
        #expect(RestoreCopy.sprigs(0) == nil)
        #expect(RestoreCopy.sprigs(1) == "and 1 Sprig in your collection")
        #expect(RestoreCopy.sprigs(3) == "and 3 Sprigs in your collection")
    }

    /// The words Android shows, and the one line the iPhone words differently.
    @Test func theCopyIsTheAndroidCopyButForTheLineThatNamesAndroid() {
        #expect(RestoreCopy.label == "KEPT")
        #expect(RestoreCopy.headline == "Welcome back.")
        #expect(RestoreCopy.found == "We found")
        #expect(RestoreCopy.startFresh == "Start fresh")
        #expect(RestoreCopy.restore == "Restore what I had")
        #expect(RestoreCopy.note == "Start fresh deletes these. You can't undo it.")
        #expect(!IPhoneCopy.restoreBody.contains("Android"))
    }
}
