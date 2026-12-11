import Foundation
import KeptAnalytics
import KeptCore
import KeptData
import Testing
@testable import KeptFeatures

/// Port of `RestoreHoldsBackTest`. Nothing runs behind the restore question (#319, plan item 2;
/// review on PR #320). With restored data and the question pending, a return to the front, a
/// change of the stored state and a change of day refresh no lock, schedule no reminders and
/// roll no day over; once the person has chosen, the same calls do all three.
///
/// Android's other half, a boot while the question is pending, is the monitor extension's
/// wake-up here: `MonitorSessionTests` in the lock package.
@MainActor
struct RestoreHoldsBackTests {
    @Test func aResumeWhileTheQuestionIsPendingRunsNothing() async throws {
        let phone = try await RestoredPhone()
        await AppViewModel(deps: phone.deps).onResume()
        #expect(phone.seams.refreshed == 0, "lock refreshed")
        #expect(phone.seams.rescheduled == 0, "reminders scheduled")
        #expect(try await phone.rolledOver() == nil, "rolled over")
    }

    @Test func onceChosenAResumeRefreshesTheLockSchedulesAndRollsOver() async throws {
        let phone = try await RestoredPhone()
        await phone.gate.clear()
        await AppViewModel(deps: phone.deps).onResume()
        #expect(phone.seams.refreshed == 1, "lock not refreshed")
        #expect(phone.seams.rescheduled == 1, "no reminders scheduled")
        #expect(try await phone.rolledOver() == RestoredPhone.today.minusDays(1))
    }

    /// What the app's own watchers call when the stored state or the clock changes: on Android
    /// only the resume and the boot receiver reach the lock, here these do too.
    @Test func aStateOrDayChangeWhileTheQuestionIsPendingRunsNothing() async throws {
        let phone = try await RestoredPhone()
        await phone.deps.stateChanged()
        await phone.deps.dayMayHaveChanged()
        #expect(phone.seams.refreshed == 0)
        #expect(phone.seams.rescheduled == 0)
        #expect(try await phone.rolledOver() == nil)

        await phone.gate.clear()
        await phone.deps.stateChanged()
        #expect(phone.seams.refreshed == 1)
        #expect(phone.seams.rescheduled == 1)
        await phone.deps.dayMayHaveChanged()
        #expect(phone.seams.refreshed == 2)
        #expect(try await phone.rolledOver() == RestoredPhone.today.minusDays(1))
    }

    /// The shell's part after a choice: it swaps to where the choice leads and runs what was held back.
    @Test func settlingTheQuestionRunsWhatWasHeldBack() async throws {
        let phone = try await RestoredPhone()
        let vm = AppViewModel(deps: phone.deps)
        await vm.start()
        #expect(vm.startDestination == .restore)
        #expect(phone.seams.refreshed == 0)

        // "Restore what I had", as the screen does it.
        await phone.gate.clear()
        await vm.restoreSettled(.home)
        #expect(vm.startDestination == .home)
        #expect(phone.seams.refreshed == 1)
        #expect(phone.seams.rescheduled == 1)
        #expect(try await phone.rolledOver() == RestoredPhone.today.minusDays(1))
    }

    /// After "Start fresh" there is nothing to lock: onboarding opens and nothing is scheduled.
    @Test func settlingOnStartFreshOpensOnboardingAndSchedulesNothing() async throws {
        let phone = try await RestoredPhone()
        let vm = AppViewModel(deps: phone.deps)
        await vm.start()
        try await phone.deps.wiper.wipe()
        await phone.gate.clear()
        await vm.restoreSettled(.onboarding)
        #expect(vm.startDestination == .onboarding)
        #expect(phone.seams.refreshed == 0)
        #expect(phone.seams.rescheduled == 0)
    }
}

/// Where the app starts (#319): `RestoreRules.startScreen`, read from the real store and gate.
@MainActor
struct RestoreStartTests {
    private func start(_ phone: RestoredPhone) async -> RoutePattern? {
        let vm = AppViewModel(deps: phone.deps)
        await vm.start()
        return vm.startDestination
    }

    @Test func restoredDataOpensTheQuestionFirst() async throws {
        let phone = try await RestoredPhone()
        #expect(await start(phone) == .restore)
        #expect(await phone.gate.isPending(), "asked again next time until a choice is made")
        #expect(await start(phone) == .restore)
    }

    /// Onboarding was not finished but habits were picked: still worth asking about.
    @Test func restoredHabitsWithOnboardingUnfinishedStillAsk() async throws {
        let phone = try await RestoredPhone(onboardingDone: false)
        #expect(await start(phone) == .restore)
    }

    /// Restored but empty: nothing to ask about, so the question goes and onboarding opens.
    @Test func aRestoreThatBroughtNothingBackOpensOnboardingAndIsSettled() async throws {
        let phone = try await RestoredPhone(habits: [], onboardingDone: false)
        #expect(await phone.gate.isPending())
        #expect(await start(phone) == .onboarding)
        #expect(await !phone.gate.isPending())
    }

    /// The same data on the install that made it: KEPT opens as it always has.
    @Test func dataThatWasNotRestoredOpensHome() async throws {
        let phone = try await RestoredPhone(.thisInstall)
        #expect(await start(phone) == .home)
    }

    /// An update from a build that left no mark: the data is adopted, never asked about.
    @Test func dataFromBeforeTheMarkOpensHomeAndIsAdopted() async throws {
        let phone = try await RestoredPhone(.beforeTheMark)
        #expect(try await !phone.deps.prefs.installMarked())
        #expect(await start(phone) == .home)
        #expect(try await phone.deps.prefs.installMarked())
        #expect(FileManager.default.fileExists(atPath: phone.container.appendingPathComponent(RestoreGate.file).path))
    }

    @Test func aNewInstallOpensOnboardingAndLeavesItsMark() async throws {
        let store = try TestStore(RestoredPhone.today)
        let container = FileManager.default.temporaryDirectory.appendingPathComponent("new-\(UUID().uuidString)", isDirectory: true)
        var deps = store.deps
        deps.restoreGate = RestoreGate(directory: container, prefs: deps.prefs)
        let vm = AppViewModel(deps: deps)
        await vm.start()
        #expect(vm.startDestination == .onboarding)
        #expect(try await deps.prefs.installMarked())
    }

    @Test func theStartScreensMapToTheirRoutes() {
        #expect(routeFor(.restore) == .restore)
        #expect(routeFor(.home) == .home)
        #expect(routeFor(.onboarding) == .onboarding)
        #expect(screenNameFor(.restore) == Screens.restore)
    }
}
