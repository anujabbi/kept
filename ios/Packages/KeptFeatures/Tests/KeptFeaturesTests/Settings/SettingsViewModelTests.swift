import Foundation
import KeptAccount
import KeptAnalytics
import KeptCore
import KeptData
import Testing
@testable import KeptFeatures

/// What `SettingsViewModel` does with the account, the permissions, the reminders and the
/// exceptions: the parts the Android behaviour tests leave to the device, and the parts that are
/// the iPhone's own (Sign in with Apple, Apple's exceptions picker, awaited permissions).
@MainActor
struct SettingsViewModelTests {
    private func world(_ hhmm: String = "09:00", account: AccountState = .signedOut, habit: Bool = false) async throws -> SettingsWorld {
        let world = try SettingsWorld("2026-11-25", hhmm, account: account)
        try await world.deps.prefs.updateSettings { s in
            var changed = s
            changed.onboardingDone = true
            return changed
        }
        if habit { _ = try await world.deps.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 10, unit: "pages") }
        return world
    }

    // Account ------------------------------------------------------------------------------------

    @Test func signInIsBusyWhileItsSheetIsOpenAndASecondTapDoesNothing() async throws {
        let world = try await world()
        let vm = world.settings()
        world.accounts.hold()
        vm.signIn()
        #expect(vm.signInState == .busy)
        #expect(!vm.signingInWithApple)
        vm.signIn()
        vm.signInWithApple()
        await world.await("the sheet") { world.accounts.calls == ["google"] }
        world.accounts.release()
        await world.await("the sign-in") { vm.signInState == .idle }
        await world.await("the account") { vm.account == .signedIn(email: "sam.rivera@gmail.com", displayName: "Sam Rivera") }
        #expect(world.accounts.calls == ["google"])
    }

    @Test func signInWithAppleRunsApplesSheetAndSaysWhichRowIsBusy() async throws {
        let world = try await world()
        let vm = world.settings()
        world.accounts.hold()
        vm.signInWithApple()
        #expect(vm.signInState == .busy)
        #expect(vm.signingInWithApple)
        world.accounts.release()
        await world.await("the sign-in") { vm.signInState == .idle }
        #expect(world.accounts.calls == ["apple"])
        await world.await("the account") { if case .signedIn = vm.account { true } else { false } }
    }

    @Test func aSignInThatFailsLeavesItsLineAndStaysSignedOut() async throws {
        let world = try await world()
        let vm = world.settings()
        world.accounts.nextSignIn(.cancelled)
        vm.signIn()
        await world.await("the answer") { vm.signInState != .busy }
        #expect(vm.signInState == .error(message: AccountCopy.cancelled))
        world.accounts.nextSignIn(.failed(cause: nil, offline: true))
        vm.signInWithApple()
        await world.await("the answer") { vm.signInState != .busy }
        #expect(vm.signInState == .error(message: AccountCopy.failedOffline))
        #expect(vm.account == .signedOut)
    }

    @Test func signOutIsBusyUntilTheAccountHasLeftSignedIn() async throws {
        let world = try await world(account: .signedIn(email: "sam.rivera@gmail.com", displayName: "Sam Rivera"))
        let vm = world.settings()
        world.accounts.hold()
        vm.signOut()
        #expect(vm.signingOut)
        // A second tap, and Delete account, do nothing meanwhile.
        vm.signOut()
        vm.deleteAccount()
        #expect(vm.delete == .idle)
        world.accounts.release()
        await world.await("the sign out") { !vm.signingOut }
        // The rows change in the same step as the busy flag: no "Sign out" flashing back.
        #expect(vm.account == .signedOut)
        #expect(world.accounts.calls == ["signOut"])
    }

    @Test func deletingTheAccountSignsOutAndLeavesTheGreenLineUntilTheTabIsLeft() async throws {
        let world = try await world(account: .signedIn(email: "sam.rivera@gmail.com", displayName: "Sam Rivera"))
        let vm = world.settings()
        world.accounts.hold()
        vm.deleteAccount()
        #expect(vm.delete == .busy)
        vm.deleteAccount()
        vm.signOut()
        #expect(!vm.signingOut)
        world.accounts.release()
        await world.await("the delete") { vm.delete == .deleted }
        #expect(vm.account == .signedOut)
        #expect(world.accounts.calls == ["delete"])
        vm.clearDeleted()
        #expect(vm.delete == .idle)
    }

    @Test func aDeleteThatFailsLeavesTheRedLineStillSignedIn() async throws {
        let signedIn = AccountState.signedIn(email: "sam.rivera@gmail.com", displayName: "Sam Rivera")
        let world = try await world(account: signedIn)
        let vm = world.settings()
        world.accounts.nextDelete(.failed(cause: nil, offline: true))
        vm.deleteAccount()
        await world.await("the answer") { vm.delete != .busy }
        #expect(vm.delete == .error(message: AccountCopy.deleteFailedOffline))
        #expect(vm.account == signedIn)
        // The red line is not what leaving the tab clears.
        vm.clearDeleted()
        #expect(vm.delete == .error(message: AccountCopy.deleteFailedOffline))
        // A new sign-in attempt would clear a green line; a sign out clears the red one.
        vm.signOut()
        #expect(vm.delete == .idle)
    }

    // Reminders, usage data, permissions ---------------------------------------------------------

    @Test func switchingRemindersOffStoresItReschedulesAndClearsWhatIsDelivered() async throws {
        let world = try await world()
        let vm = world.settings()
        await vm.setReminders(false).value
        #expect(try await !world.deps.prefs.currentSettings().remindersEnabled)
        #expect(world.seams.rescheduled == 1)
        #expect(world.seams.refreshed == 1)
        #expect(world.seams.cleared == 1)
        await vm.setReminders(true).value
        #expect(try await world.deps.prefs.currentSettings().remindersEnabled)
        #expect(world.seams.rescheduled == 2)
        #expect(world.seams.cleared == 1)
    }

    @Test func settingTheLockWindowStoresItAndBringsTheLockAndRemindersInLine() async throws {
        let world = try await world()
        let vm = world.settings()
        await vm.setLockWindow(from: 8 * 60, due: 20 * 60).value
        let stored = try await world.deps.prefs.currentSettings()
        #expect(stored.lockFromMinute == 8 * 60)
        #expect(stored.dueMinute == 20 * 60)
        #expect(world.seams.refreshed == 1)
        #expect(world.seams.rescheduled == 1)
        await vm.restartService().value
        #expect(world.seams.refreshed == 2)
    }

    @Test func aSetThatChangesNothingSavesNothingAndAsksNothing() async throws {
        let world = try await world(habit: true)
        let vm = world.settings()
        await world.await("the lock hold") { vm.lockHold.daily }
        vm.requestSetLockWindow(field: .giveUp, picked: 21 * 60, from: 7 * 60, due: 21 * 60)
        #expect(vm.pendingLockChange == nil)
        #expect(world.seams.rescheduled == 0)
    }

    @Test func usageDataAndBreakLengthAreStored() async throws {
        let world = try await world()
        let vm = world.settings()
        await vm.setAnalyticsEnabled(false).value
        #expect(try await !world.deps.prefs.currentSettings().analyticsEnabled)
        await vm.setBreakDuration(60).value
        #expect(try await world.deps.prefs.currentSettings().breakDurationMin == 60)
    }

    @Test func oneGrantTapReportsOneAnswerAndTheCardsAreReadAgain() async throws {
        let world = try await world()
        let vm = world.settings()
        let states = PermissionStates()
        #expect(!states.loaded)
        #expect(states.off == 0)
        await states.refresh(perms: vm.permissions, kinds: PermissionKind.allCases)
        #expect(states.off == 3)
        await states.grant(.screenTime, perms: vm.permissions, kinds: PermissionKind.allCases, onAnswer: vm.reportPermissionAnswer)
        #expect(world.permissions.requests == [.screenTime])
        #expect(states.granted(.screenTime))
        #expect(states.off == 2)
        #expect(world.analytics.events == [AnalyticsEvents.permissionGranted])
        #expect(world.analytics.properties(of: AnalyticsEvents.permissionGranted) == [[AnalyticsProperties.permission: .string("screen_time")]])
        // Granted or taken away in the Settings app: the page reads it on the way back.
        world.permissions.set(.screenTime, false)
        await states.refresh(perms: vm.permissions, kinds: PermissionKind.allCases)
        #expect(states.off == 3)
        vm.reportPermissionAnswer(kind: .camera, granted: false)
        #expect(world.analytics.properties(of: AnalyticsEvents.permissionDenied) == [[AnalyticsProperties.permission: .string("camera")]])
    }

    // Exceptions (the iPhone's: one selection from Apple's picker) --------------------------------

    @Test func theExceptionsCountComesFromTheStoredSelection() async throws {
        let world = try await world()
        let vm = world.settings()
        await world.await("the first read") { vm.state.loaded }
        #expect(SettingsPage.of(s: vm.state, permissionsOff: 0).exceptions == 0)
        try await world.deps.lock.setExceptions(selection: Data([1, 2, 3]), count: 2)
        await world.await("the count") { vm.state.exceptions.count == 2 }
        #expect(SettingsPage.of(s: vm.state, permissionsOff: 0).exceptions == 2)
        #expect(ExceptionsLines.count(0) == "Everything locks")
        #expect(ExceptionsLines.count(2) == "2 apps stay open")
        #expect(ExceptionsLines.choose(0) == "Choose apps")
        #expect(ExceptionsLines.choose(2) == "Change apps")
    }

    /// Which app is never reported: only that there are more exceptions, or fewer.
    @Test func theExceptionsPageReportsMoreOrFewerExceptionsAndNothingElse() async throws {
        let world = try await world()
        let page = world.settings()
        page.reportsExceptions = true
        // The Settings tab under it follows the same store and reports nothing.
        let tab = world.settings()
        await world.await("the first read") { page.state.loaded && tab.state.loaded }
        try await world.deps.lock.setExceptions(selection: Data([1]), count: 2)
        await world.await("the count") { page.state.exceptions.count == 2 && tab.state.exceptions.count == 2 }
        try await world.deps.lock.setExceptions(selection: Data([2]), count: 1)
        await world.await("the count") { page.state.exceptions.count == 1 && tab.state.exceptions.count == 1 }
        #expect(world.analytics.events == [AnalyticsEvents.exceptionAdded, AnalyticsEvents.exceptionRemoved])
        #expect(world.analytics.properties(of: AnalyticsEvents.exceptionAdded) == [[:]])
    }

    @Test func openingThePickerDuringALockAsksFirst() async throws {
        let world = try await world(habit: true)
        let vm = world.settings()
        await world.await("the lock hold") { vm.lockHold.daily }
        var opened = 0
        vm.requestChangeExceptions { opened += 1 }
        #expect(opened == 0)
        #expect(vm.pendingLockChange?.message == IPhoneCopy.exceptionsWhileLocked)
        vm.cancelPendingLockChange()
        #expect(opened == 0)
        vm.requestChangeExceptions { opened += 1 }
        vm.confirmPendingLockChange()
        #expect(opened == 1)
        #expect(world.analytics.lockEvents == [.string("exception_on")])
    }

    @Test func openingThePickerWithNoLockAsksNothing() async throws {
        // 10:00 pm: past the give-up time, and night lockdown is off.
        let world = try await world("22:00", habit: true)
        let vm = world.settings()
        await world.await("the first read") { vm.state.loaded }
        var opened = 0
        vm.requestChangeExceptions { opened += 1 }
        #expect(opened == 1)
        #expect(vm.pendingLockChange == nil)
    }

    // Habits -------------------------------------------------------------------------------------

    /// The iPhone has no watchdog to bring the day's counts in line later: adding or removing a
    /// habit does it at once.
    @Test func addingAndRemovingAHabitReportsItAndBringsTheDaysCountsInLine() async throws {
        let world = try await world(habit: true)
        let vm = world.settings()
        await vm.addHabit(HabitDraft(title: "Tidy room", photo: true)).value
        #expect(try await world.habitTitles() == ["Read", "Tidy room"])
        #expect(try await world.deps.days.get(world.deps.time.today())?.habitsTotal == 2)
        #expect(world.analytics.properties(of: AnalyticsEvents.habitAdded) == [[AnalyticsProperties.proofType: .string("photo")]])
        let tidy = try #require(try await world.habits().last)
        await vm.removeHabit(tidy.id).value
        #expect(try await world.deps.days.get(world.deps.time.today())?.habitsTotal == 1)
        #expect(world.analytics.events == [AnalyticsEvents.habitAdded, AnalyticsEvents.habitRemoved])
    }

    @Test func atTheLimitNothingIsAddedAndNothingIsReported() async throws {
        let world = try await world()
        for i in 1...HabitLimits.maxHabits { _ = try await world.deps.habits.addHabit(title: "Habit \(i)", iconKey: "star", proofType: .manual, targetValue: 1, unit: "times") }
        let vm = world.settings()
        await vm.addHabit(HabitDraft(title: "One more")).value
        #expect(try await world.habits().count == HabitLimits.maxHabits)
        #expect(world.analytics.events.isEmpty)
    }

    @Test func removingAHabitDuringTheDailyLockAsksFirst() async throws {
        let world = try await world(habit: true)
        let read = try #require(try await world.habits().first)
        let vm = world.settings()
        await world.await("the lock hold") { vm.lockHold.daily }
        var removed = 0
        vm.requestRemoveHabit(id: read.id) { removed += 1 }
        #expect(vm.pendingLockChange?.message == HabitsCopy.removeWhileLocked)
        #expect(removed == 0)
        vm.confirmPendingLockChange()
        #expect(removed == 1)
        try await world.await("the removal") { try await world.habits().isEmpty }
        #expect(world.analytics.lockEvents == [.string("habit_removed")])
    }
}
