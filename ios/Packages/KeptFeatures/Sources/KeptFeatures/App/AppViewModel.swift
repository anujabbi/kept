// Port of feature/app/AppViewModel.kt.

import KeptCore
import KeptData
import Observation

/// Decides where the app starts and does the work every return to the front needs.
@MainActor @Observable
public final class AppViewModel {
    /// Nil until the store has been read; then the restore question, onboarding or home.
    public private(set) var startDestination: RoutePattern?

    private let deps: Dependencies

    public init(deps: Dependencies) {
        self.deps = deps
    }

    /// Reads where to start. The root view calls it once.
    public func start() async {
        // A store no marking build has opened yet is this install's own (see `RestoreGate`).
        await deps.restoreGate.adoptIfUnmarked()
        let done = (try? await deps.prefs.currentSettings().onboardingDone) ?? false
        var pending = await deps.restoreGate.isPending()
        let habits = (try? await deps.graph.database.habitDao().active().count) ?? 0
        let hasData = RestoreRules.hasData(activeHabits: habits, onboardingDone: done)
        // Restored but empty (#319): nothing to ask about, so the question goes and onboarding opens.
        if pending, !hasData {
            await deps.restoreGate.clear()
            pending = false
        }
        startDestination = routeFor(RestoreRules.startScreen(restorePending: pending, hasData: hasData, onboardingDone: done))
    }

    /// Onboarding finished: the shell swaps to the tabs.
    public func onboardingDone() { startDestination = .home }

    /// The restore question was answered (#319): the shell swaps to where the choice leads, and
    /// the lock, rollover and reminders, held back while the question showed, run now.
    public func restoreSettled(_ next: StartScreen) async {
        startDestination = routeFor(next)
        await onResume()
    }

    /// Every time the app comes to the front: close any days that ended, then bring the shields
    /// and reminders in line. Android starts its lock service and schedules its workers here.
    public func onResume() async {
        // Nothing runs behind the restore question (#319): restored habits must not lock the
        // phone, roll days over or schedule reminders before the person has chosen. The shell
        // calls this again once they have (`restoreSettled`).
        if await deps.restoreGate.isPending() { return }
        guard (try? await deps.prefs.currentSettings().onboardingDone) == true else { return }
        await deps.dayMayHaveChanged()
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
