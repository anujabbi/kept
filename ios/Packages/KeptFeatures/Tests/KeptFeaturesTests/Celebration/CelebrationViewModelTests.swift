import KeptAnalytics
import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// `CelebrationViewModel` and `RevealViewModel` on an in-memory store: what the Android app's
/// `CelebrationHost` and "Sprig evolves" screen do with theirs. No Kotlin test behind this one
/// (the Android view models are exercised through the lock screen's tests and by hand).
@MainActor
struct CelebrationViewModelTests {
    private let day = LocalDate.of(2026, 11, 25)

    /// A store past onboarding with one habit, at 9:00.
    private func oneHabit() async throws -> (store: TestStore, habit: Int) {
        let store = try TestStore(day, hour: 9)
        try await store.deps.prefs.updateSettings { settings in
            var done = settings
            done.onboardingDone = true
            return done
        }
        let habit = try await store.deps.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
        return (store, habit)
    }

    @Test func theMomentIsDueOnceTheDayIsFinishedAndPlaysOnce() async throws {
        let (store, habit) = try await oneHabit()
        try await store.deps.sprig.update { sprig in
            var twelve = sprig
            twelve.streakDays = 12
            return twelve
        }
        let vm = CelebrationViewModel(deps: store.deps)
        let watching = Task { await vm.run() }
        defer { watching.cancel() }
        try await eventually("the view model follows the store") { vm.state.streakDays == 12 }
        #expect(!vm.state.due && !vm.showing)
        #expect(vm.state.form == SprigForm.forStreak(12))

        _ = try await store.deps.actions.complete(habitId: habit)
        try await eventually("the finished day is due") { vm.state.due }

        // The host begins it: claimed in the store, up, with its intro still to play.
        vm.begin()
        vm.begin()
        try await eventually("the moment is up") { vm.showing }
        #expect(vm.introPending)
        let settings = try await store.settings()
        #expect(settings.celebrationShownDate == day.description && settings.celebrationPendingDate == nil)
        try await eventually("claimed, it is no longer due") { !vm.state.due }
        #expect(store.analytics.screens == [Screens.celebration], "it is a screen in its own right, reported once")

        vm.introStarted()
        #expect(!vm.introPending)
        vm.dismiss()
        #expect(!vm.showing)

        // It played today: nothing brings it back.
        vm.begin()
        try await Task.sleep(for: .milliseconds(100))
        #expect(!vm.showing)
        #expect(store.analytics.screens == [Screens.celebration])
    }

    @Test func aMomentTheLockedScreenPlayedIsNotPlayedAgain() async throws {
        let (store, habit) = try await oneHabit()
        // Finished on the Locked screen, which plays the moment itself and claims it.
        _ = try await store.deps.actions.complete(habitId: habit, momentShown: true)
        #expect(try await store.deps.actions.claimMoment())
        let vm = CelebrationViewModel(deps: store.deps)
        let watching = Task { await vm.run() }
        defer { watching.cancel() }
        try await store.deps.sprig.update { sprig in
            var three = sprig
            three.streakDays = 3
            return three
        }
        try await eventually("the view model follows the store") { vm.state.streakDays == 3 }
        #expect(!vm.state.due)
        vm.begin()
        try await Task.sleep(for: .milliseconds(100))
        #expect(!vm.showing)
    }

    @Test func aDayFinishedTooLateIsNotCelebrated() async throws {
        let (store, habit) = try await oneHabit()
        store.goTo(day, hour: 21, minute: 30)
        _ = try await store.deps.actions.complete(habitId: habit)
        let vm = CelebrationViewModel(deps: store.deps)
        let watching = Task { await vm.run() }
        defer { watching.cancel() }
        try await store.deps.sprig.update { sprig in
            var three = sprig
            three.streakDays = 3
            return three
        }
        try await eventually("the view model follows the store") { vm.state.streakDays == 3 }
        #expect(!vm.state.due)
    }

    /// The host over the app: touches go through it until the moment is up, a tap on the moment
    /// carries on, and then they go through again.
    @Test func theHostTakesTouchesOnlyWhileTheMomentIsUp() async throws {
        #expect(CelebrationHost.fadeInMs == 220 && CelebrationHost.fadeOutMs == 260)
        try await LiveStage.whenClicksLand {
            let (store, habit) = try await oneHabit()
            var behind = 0
            var carriedOn = 0
            let vm = CelebrationViewModel(deps: store.deps)
            let stage = LiveStage {
                ZStack {
                    Color.white.onTapGesture { behind += 1 }
                    CelebrationHost(vm: vm, onCarriedOn: { carriedOn += 1 })
                }
            }
            defer { stage.close() }
            await stage.settle()
            try await stage.click(x: 200, y: 400)
            #expect(behind == 1, "nothing is up: the app behind takes the tap")

            _ = try await store.deps.actions.complete(habitId: habit)
            try await eventually("the host claims the moment") { try await store.settings().celebrationShownDate == day.description }
            await stage.settle()
            await stage.settle()
            try await stage.click(x: 200, y: 400)
            #expect(behind == 1, "the moment takes the tap")
            // The carry on is heard once the moment is down (the review ask, #270).
            #expect(carriedOn == 1)
            #expect(!vm.showing)
            await stage.settle()
            try await stage.click(x: 200, y: 400)
            #expect(behind == 2, "carried on: the app behind is back")
            #expect(carriedOn == 1, "and it is not heard again")
        }
    }

    // --- Sprig evolves -----------------------------------------------------------------------------

    /// The unlocks Home has still to show, as stored now.
    private func unseen(_ store: TestStore) async -> [GalleryCard] {
        var stream = store.deps.sprig.unseenUnlocks().makeAsyncIterator()
        return await stream.next() ?? []
    }

    @Test func theRevealShowsItsUnlockAndMarksItSeen() async throws {
        let store = try TestStore(day)
        try await store.deps.sprig.insertUnlock(form: .bud, date: day.minusDays(1), streak: 3)
        try await store.deps.sprig.insertUnlock(form: .thicket, date: day, streak: 14)
        let thicket = try #require(await unseen(store).first { $0.form == .thicket })

        let vm = RevealViewModel(deps: store.deps, galleryId: thicket.id)
        #expect(vm.card == nil)
        let watching = Task { await vm.run() }
        defer { watching.cancel() }
        try await eventually("the card loads") { vm.card != nil }
        #expect(vm.card?.form == .thicket && vm.card?.streakAtUnlock == 14)
        #expect(vm.card?.seen == false)

        vm.seen()
        try await eventually("it is marked seen") { vm.card?.seen == true }
        // Only this one: the other unlock is still waiting for Home to show it.
        #expect(await unseen(store).map(\.form) == [.bud])

        #expect(vm.introPending)
        vm.introStarted()
        #expect(!vm.introPending)
    }

    @Test func aRevealOfNothingShowsNothing() async throws {
        let store = try TestStore(day)
        try await store.deps.sprig.insertUnlock(form: .bud, date: day, streak: 3)
        let vm = RevealViewModel(deps: store.deps, galleryId: 999)
        let watching = Task { await vm.run() }
        defer { watching.cancel() }
        try await Task.sleep(for: .milliseconds(100))
        #expect(vm.card == nil)
    }
}
