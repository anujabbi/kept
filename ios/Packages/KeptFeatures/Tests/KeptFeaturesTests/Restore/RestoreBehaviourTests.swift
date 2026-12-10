import Foundation
import KeptAccount
import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// Port of `RestoreBehaviourTest`. The question after a backup brought KEPT's data back (#319),
/// driven as a person would: the screen over a real in-memory store, the real preferences and a
/// real gate, and each choice tapped.
@MainActor
struct RestoreBehaviourTests {
    /// The screen on a stage, with what it chose.
    private final class Shown {
        var chosen: StartScreen?
    }

    private func show(_ phone: RestoredPhone, _ body: @MainActor (LiveStage, Shown) async throws -> Void) async throws {
        try await LiveStage.whenClicksLand {
            let shown = Shown()
            let stage = LiveStage { RestoreScreen(deps: phone.deps, onChosen: { shown.chosen = $0 }) }
            defer { stage.close() }
            try await eventually("what came back is listed") {
                await stage.settle()
                return stage.tags.has("restore_found")
            }
            try await body(stage, shown)
        }
    }

    private func loaded(_ phone: RestoredPhone) async -> RestoreViewModel {
        let vm = RestoreViewModel(deps: phone.deps)
        await vm.load()
        return vm
    }

    @Test func itSaysWelcomeBackAndWhatItFound() async throws {
        let phone = try await RestoredPhone()
        let found = try #require(await loaded(phone).found)
        #expect(found == RestoreFound(habitNames: ["Exercise", "Read"], streakDays: 12, sprigs: 3))
        // What the screen draws from it.
        #expect(RestoreCopy.headline == "Welcome back.")
        #expect(IPhoneCopy.restoreBody == "KEPT was on your iPhone before, and iOS brought back what you had.")
        #expect(RestoreCopy.found == "We found")
        #expect(RestoreCopy.habits(found.habitNames.count) == "2 habits")
        #expect(found.habitNames.joined(separator: ", ") == "Exercise, Read")
        #expect(RestoreCopy.streak(found.streakDays) == "12 day streak")
        #expect(RestoreCopy.sprigs(found.sprigs) == "and 3 Sprigs in your collection")
        #expect(RestoreCopy.note == "Start fresh deletes these. You can't undo it.")
        // And it is drawn: the group, both buttons and the note are on the page.
        let tags = try RestoreRender.draw("restore_behaviour", found).tags
        for tag in ["restore", "restore_headline", "restore_body", "restore_sprig", "restore_found", "restore_start_fresh", "restore_keep", "restore_note"] {
            #expect(tags.has(tag), "\(tag)")
        }
    }

    /// Start fresh is the ink primary, on top; Restore is the outline below it.
    @Test func startFreshIsThePrimaryButton() async throws {
        let tags = try RestoreRender.draw("restore_behaviour", RestoreFixtures.found).tags
        let fresh = try tags.frame("restore_start_fresh")
        let keep = try tags.frame("restore_keep")
        #expect(fresh.maxY <= keep.minY)
        #expect(RestoreCopy.startFresh == "Start fresh")
        #expect(RestoreCopy.restore == "Restore what I had")
        // Both are as wide as the page allows and no shorter than a finger.
        for button in [fresh, keep] {
            #expect(button.height >= 56)
            #expect(abs(button.width - (Screen.phone.widthPoints - 40)) <= 0.5)
        }
    }

    @Test func startFreshDeletesEverythingRestoredAndOpensOnboarding() async throws {
        let phone = try await RestoredPhone()
        let vm = await loaded(phone)
        vm.startFresh()
        try await eventually("a choice is done") { vm.chosen != nil }
        #expect(vm.chosen == .onboarding)
        #expect(try await phone.activeHabits().isEmpty)
        #expect(try await phone.sprigs() == 0)
        #expect(try await phone.streak() == 0)
        #expect(try await !phone.deps.prefs.currentSettings().onboardingDone)
        #expect(!FileManager.default.fileExists(atPath: phone.proof.path))
        #expect(phone.accounts.calls == ["clearOnPhone"], "a restored sign-in is forgotten on the phone, with no server call")
        #expect(await !phone.gate.isPending())
    }

    @Test func restoreKeepsTheDataAndOpensHome() async throws {
        let phone = try await RestoredPhone()
        let vm = await loaded(phone)
        vm.restore()
        try await eventually("a choice is done") { vm.chosen != nil }
        #expect(vm.chosen == .home)
        #expect(try await phone.activeHabits() == ["Exercise", "Read"])
        #expect(try await phone.sprigs() == 3)
        #expect(try await phone.streak() == 12)
        #expect(phone.proofKept)
        #expect(phone.accounts.calls.isEmpty)
        #expect(phone.accounts.current == .signedIn(email: "sam.rivera@gmail.com", displayName: "Sam Rivera"))
        #expect(await !phone.gate.isPending())
    }

    /// A restore that stopped part way through onboarding goes back to onboarding.
    @Test func restoreWithOnboardingUnfinishedOpensOnboarding() async throws {
        let phone = try await RestoredPhone(onboardingDone: false)
        let vm = await loaded(phone)
        vm.restore()
        try await eventually("a choice is done") { vm.chosen != nil }
        #expect(vm.chosen == .onboarding)
        #expect(try await phone.activeHabits() == ["Exercise", "Read"])
    }

    @Test func nothingIsChosenUntilAButtonIsTapped() async throws {
        let phone = try await RestoredPhone()
        let vm = await loaded(phone)
        #expect(vm.chosen == nil)
        #expect(await phone.gate.isPending())
        #expect(try await phone.activeHabits() == ["Exercise", "Read"])
    }

    /// One choice only: Restore tapped while Start fresh is running does nothing.
    @Test func aSecondTapWhileTheFirstIsRunningDoesNothing() async throws {
        let phone = try await RestoredPhone()
        let vm = await loaded(phone)
        vm.startFresh()
        vm.restore()
        vm.startFresh()
        try await eventually("a choice is done") { vm.chosen != nil }
        #expect(vm.chosen == .onboarding)
        #expect(phone.accounts.calls == ["clearOnPhone"], "the wipe ran once")
    }

    /// The same two choices, through the drawn buttons.
    @Test func tappingStartFreshOnTheScreenWipesAndChoosesOnboarding() async throws {
        let phone = try await RestoredPhone()
        try await show(phone) { stage, shown in
            #expect(shown.chosen == nil)
            try await stage.click("restore_start_fresh")
            try await eventually("the screen says where to go") {
                await stage.settle()
                return shown.chosen != nil
            }
            #expect(shown.chosen == .onboarding)
            #expect(try await phone.activeHabits().isEmpty)
            #expect(await !phone.gate.isPending())
        }
    }

    @Test func tappingRestoreOnTheScreenKeepsTheDataAndChoosesHome() async throws {
        let phone = try await RestoredPhone()
        try await show(phone) { stage, shown in
            try await stage.click("restore_keep")
            try await eventually("the screen says where to go") {
                await stage.settle()
                return shown.chosen != nil
            }
            #expect(shown.chosen == .home)
            #expect(try await phone.activeHabits() == ["Exercise", "Read"])
            #expect(await !phone.gate.isPending())
        }
    }
}
