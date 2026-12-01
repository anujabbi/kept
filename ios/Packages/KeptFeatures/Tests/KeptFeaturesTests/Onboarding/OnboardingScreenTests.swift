import CoreGraphics
import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// The onboarding screen itself: for every state of its view model it draws that step, built from
/// that state. No Kotlin file behind this one; on Android the same is seen by running the app.
@MainActor
struct OnboardingScreenTests {
    private let world: OnboardingWorld
    private let vm: OnboardingViewModel

    init() throws {
        world = try OnboardingWorld("2026-11-23", "09:00")
        vm = OnboardingViewModel(deps: world.deps)
    }

    private func drawing(_ name: String, @ViewBuilder _ view: () -> some View) throws -> GoldenPixels {
        try Shot.page(name) { view() }
        guard let image = PageGolden.load(Render.directory.appendingPathComponent("\(name).png")), let pixels = GoldenPixels(image) else {
            throw PageGolden.Failure.missing("the drawing \(name)")
        }
        return pixels
    }

    /// The screen at the view model's state is `step` drawn alone: no pixel is further apart than
    /// the last bits of a blended edge (the screen draws its step through one more layer).
    private func expectScreenDraws(_ what: String, @ViewBuilder _ step: () -> some View, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let screen = try drawing("onboarding_screen") { OnboardingScreen(vm: vm, deps: world.deps, onDone: {}) }
        let alone = try drawing("onboarding_screen_step") { step() }
        guard let difference = screen.difference(from: alone, tolerance: 8) else {
            Issue.record("\(what): the two drawings differ in size", sourceLocation: sourceLocation)
            return
        }
        #expect(difference.share == 0, "\(what): the screen does not draw this step", sourceLocation: sourceLocation)
    }

    @Test func theScreenDrawsTheStepItsViewModelIsAt() throws {
        let s = { self.vm.state }
        try expectScreenDraws("welcome") { WelcomeStep(onStart: {}) }
        vm.next()
        try expectScreenDraws("sign in") { AccountStep(signIn: .idle, signedInAs: nil, onSignIn: {}, onBack: {}, onContinue: {}, onSkip: {}) }
        vm.skipAccount()
        vm.toggle(HabitTemplates.list[4]) // Tidy room, so the camera's card shows later
        try expectScreenDraws("habits") { HabitsStep(s: s(), onToggle: { _ in }, onCadence: { _ in }, onAddOwn: {}, onBack: {}, onContinue: {}) }
        vm.openPromise("Exercise")
        try expectScreenDraws("the promise") { OnboardingPromisePage(s: s(), onDone: { _ in }, onClose: {}) }
        vm.closePromise()
        vm.next()
        vm.setWindow(LockWindowRules.Window(fromMinute: 8 * 60, dueMinute: 20 * 60))
        try expectScreenDraws("lock window") { LockWindowStep(window: s().window, onChange: { _ in }, onBack: {}, onContinue: {}) }
        vm.next()
        vm.pickShutdownFrom(22 * 60)
        try expectScreenDraws("shutdown") { ShutdownStep(night: s().shutdown, onFrom: { _ in }, onUntil: { _ in }, onBack: {}, onContinue: {}, onSkip: {}) }
        vm.continueShutdown()
        #expect(s().step == OnboardingStep.exceptions)
        try expectScreenDraws("exceptions") { ExceptionsBody(deps: world.deps, mode: .onboarding, onBack: {}, onContinue: {}) }
        vm.next()
        #expect(s().step == OnboardingStep.permissions)
        try expectScreenDraws("permissions") {
            PermissionsBody(mode: .onboarding, perms: world.permissions, kinds: s().permissionKinds(hasCamera: hasCamera()), onAnswer: { _, _ in }, onBack: {}, onContinue: {})
        }
        vm.next()
        // Exercise is a weekly goal, so the fourth rule shows.
        try expectScreenDraws("how Sprig works") { ReadyStep(saving: false, hasWeeklyGoal: true, onBack: {}, onStart: {}) }
    }

    @Test func theScreenIsNotTheSameDrawingAtEveryStep() throws {
        // Guards the check above: two different steps do differ.
        let welcome = try drawing("onboarding_screen") { OnboardingScreen(vm: vm, deps: world.deps, onDone: {}) }
        vm.next()
        let account = try drawing("onboarding_screen_step") { OnboardingScreen(vm: vm, deps: world.deps, onDone: {}) }
        #expect((welcome.difference(from: account, tolerance: 8)?.share ?? 0) > 0.05)
    }
}
