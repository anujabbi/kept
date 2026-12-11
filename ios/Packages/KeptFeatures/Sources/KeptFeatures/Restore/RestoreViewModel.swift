// Port of feature/restore/RestoreViewModel.kt.

import KeptCore
import KeptData
import Observation

/// The question after a restore (#319): what came back, and the two choices. Each choice clears
/// the `RestoreGate` last, so it is asked again only if the app dies before the choice is done.
@MainActor @Observable
public final class RestoreViewModel {
    public private(set) var found: RestoreFound?

    /// Where to go once a choice is done; nil until then.
    public private(set) var chosen: StartScreen?

    private var busy = false
    private let deps: Dependencies

    public init(deps: Dependencies) {
        self.deps = deps
    }

    /// Reads what came back. The screen calls it once, from `.task`.
    public func load() async {
        let database = deps.graph.database
        found = RestoreFound(
            habitNames: ((try? await database.habitDao().active()) ?? []).map(\.title),
            streakDays: (try? await deps.prefs.currentSprig().streakDays) ?? 0,
            sprigs: (try? await database.galleryDao().count()) ?? 0
        )
    }

    public func startFresh() {
        choose { [deps] in
            try await deps.wiper.wipe()
            return .onboarding
        }
    }

    public func restore() {
        choose { [deps] in RestoreRules.afterRestore(try await deps.prefs.currentSettings().onboardingDone) }
    }

    /// One choice only: a second tap while the first is running does nothing.
    private func choose(_ work: @escaping @Sendable () async throws -> StartScreen) {
        if busy { return }
        busy = true
        Task {
            do {
                let next = try await work()
                await deps.restoreGate.clear()
                chosen = next
            } catch {
                // The store could not be read or written. Nothing was chosen: the question stays
                // open and the buttons work again.
                busy = false
            }
        }
    }
}
