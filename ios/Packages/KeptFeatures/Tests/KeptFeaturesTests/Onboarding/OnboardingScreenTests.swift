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

    /// The share of pixels of two drawings of one size that are more than `tolerance` (of 255) apart in a channel.
    private func apart(_ a: Pixels, _ b: Pixels, tolerance: Int = 8) -> Double {
        guard a.width == b.width, a.height == b.height else { return 1 }
        var count = 0
        for y in 0..<a.height {
            for x in 0..<a.width {
                let p = a.argb(x: x, y: y), q = b.argb(x: x, y: y)
                if p == q { continue }
                let d = max(
                    abs(Int(p >> 16 & 0xFF) - Int(q >> 16 & 0xFF)), abs(Int(p >> 8 & 0xFF) - Int(q >> 8 & 0xFF)), abs(Int(p & 0xFF) - Int(q & 0xFF))
                )
                if d > tolerance { count += 1 }
            }
        }
        return Double(count) / Double(a.width * a.height)
    }

    private func screen() throws -> Pixels {
        try sketch(OnboardingScreen(vm: vm, deps: world.deps, onDone: {}))
    }

    /// The screen at the view model's state is `step` drawn alone: no pixel is further apart than
    /// the last bits of a blended edge (the screen draws its step through one more layer).
    private func expectScreenDraws(_ what: String, @ViewBuilder _ step: () -> some View, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        // Lets a test that is waiting for its store take a turn between two drawings.
        await Task.yield()
        let share = apart(try screen(), try sketch(step()))
        #expect(share == 0, "\(what): the screen does not draw this step", sourceLocation: sourceLocation)
    }

    @Test func theScreenDrawsTheStepItsViewModelIsAt() async throws {
        let s = { self.vm.state }
        try await expectScreenDraws("welcome") { WelcomeStep(onStart: {}) }
        vm.next()
        try await expectScreenDraws("sign in") { AccountStep(signIn: .idle, signedInAs: nil, onSignIn: {}, onBack: {}, onContinue: {}, onSkip: {}) }
        vm.skipAccount()
        vm.toggle(HabitTemplates.list[4]) // Tidy room, so the camera's card can show later
        try await expectScreenDraws("habits") { HabitsStep(s: s(), onToggle: { _ in }, onCadence: { _ in }, onAddOwn: {}, onBack: {}, onContinue: {}) }
        vm.openPromise("Exercise")
        try await expectScreenDraws("the promise") { OnboardingPromisePage(s: s(), onDone: { _ in }, onClose: {}) }
        vm.closePromise()
        vm.next()
        vm.setWindow(LockWindowRules.Window(fromMinute: 8 * 60, dueMinute: 20 * 60))
        try await expectScreenDraws("lock window") { LockWindowStep(window: s().window, onChange: { _ in }, onBack: {}, onContinue: {}) }
        vm.next()
        vm.pickShutdownFrom(22 * 60)
        try await expectScreenDraws("shutdown") { ShutdownStep(night: s().shutdown, onFrom: { _ in }, onUntil: { _ in }, onBack: {}, onContinue: {}, onSkip: {}) }
        vm.continueShutdown()
        #expect(s().step == OnboardingStep.exceptions)
        try await expectScreenDraws("exceptions") { ExceptionsBody(deps: world.deps, mode: .onboarding, onBack: {}, onContinue: {}) }
        vm.next()
        #expect(s().step == OnboardingStep.permissions)
        try await expectScreenDraws("permissions") {
            PermissionsBody(mode: .onboarding, perms: world.permissions, kinds: s().permissionKinds(hasCamera: hasCamera()), onAnswer: { _, _ in }, onBack: {}, onContinue: {})
        }
        vm.next()
        // Exercise is a weekly goal, so the fourth rule shows.
        try await expectScreenDraws("how Sprig works") { ReadyStep(saving: false, hasWeeklyGoal: true, onBack: {}, onStart: {}) }
    }

    @Test func theScreenIsNotTheSameDrawingAtEveryStep() throws {
        // Guards the check above: two different steps do differ.
        let welcome = try screen()
        vm.next()
        #expect(apart(welcome, try screen()) > 0.05)
    }
}
