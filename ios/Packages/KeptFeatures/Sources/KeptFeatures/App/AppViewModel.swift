// Port of feature/app/AppViewModel.kt.

import KeptCore
import KeptData
import Observation

/// Decides where the app starts and does the work every return to the front needs.
@MainActor @Observable
public final class AppViewModel {
    /// Nil until the store has been read; then onboarding or home.
    public private(set) var startDestination: RoutePattern?

    private let deps: Dependencies

    public init(deps: Dependencies) {
        self.deps = deps
    }

    /// Reads where to start. The root view calls it once.
    public func start() async {
        let done = (try? await deps.prefs.currentSettings().onboardingDone) ?? false
        startDestination = done ? .home : .onboarding
    }

    /// Onboarding finished: the shell swaps to the tabs.
    public func onboardingDone() { startDestination = .home }

    /// Every time the app comes to the front: close any days that ended, then bring the shields
    /// and reminders in line. Android starts its lock service and schedules its workers here.
    public func onResume() async {
        guard (try? await deps.prefs.currentSettings().onboardingDone) == true else { return }
        _ = try? await deps.rollover.runPending()
        await deps.stateChanged()
    }

    /// Debug helper: -1 leaves a value unchanged.
    public func setLockWindow(from: Int, due: Int) async {
        try? await deps.prefs.updateSettings {
            var s = $0
            if from >= 0 { s.lockFromMinute = from }
            if due >= 0 { s.dueMinute = due }
            return s
        }
    }

    public func seedDemo() async {
        try? await deps.seeder.seedIfNeeded()
        startDestination = .home
        await onResume()
    }
}
