// Port of feature/settings/WeeklyGoalsViewModel.kt.

import KeptCore
import KeptData
import Observation

/// The active weekly goals, and Sprig as the setup screen draws it. `loaded` is false until the first read.
public struct WeeklyGoalsUi: Equatable, Sendable {
    public var goals: [WeeklyGoalEntity]
    public var loaded: Bool
    public var form: SprigForm
    public var wilted: Bool

    public init(goals: [WeeklyGoalEntity] = [], loaded: Bool = false, form: SprigForm = .sprig, wilted: Bool = false) {
        self.goals = goals
        self.loaded = loaded
        self.form = form
        self.wilted = wilted
    }
}

/// Weekly goals in Settings (issue #165, story #173): the list, and add, edit and delete from the
/// setup screen. The rules (the limit of three, the name and the days) hold in
/// `WeeklyGoalRepository`; a draft that cannot be saved is dropped here rather than thrown there.
///
/// Writes outlive the page: the setup screen closes as soon as it saves, as Add a habit does.
@MainActor @Observable
public final class WeeklyGoalsViewModel {
    public private(set) var state = WeeklyGoalsUi()

    @ObservationIgnored private let deps: Dependencies

    public init(deps: Dependencies) {
        self.deps = deps
    }

    /// Follows the goals and Sprig until cancelled; the screen calls it from `.task`.
    public func run() async {
        for await (g, s) in combineLatest(deps.weeklyGoals.observeGoals(), deps.sprig.state()) {
            state = WeeklyGoalsUi(goals: g, loaded: true, form: s.form, wilted: s.wilted)
        }
    }

    /// A weekly promise (#218) as a new goal, counting from today. At the limit nothing is added.
    @discardableResult
    public func add(_ d: PromiseDraft) -> Task<Void, Never> {
        Task {
            guard d.canSave, let days = d.days else { return }
            _ = try? await deps.weeklyGoals.addGoal(title: d.name, daysPerWeek: days, targetValue: d.goalTarget, unit: d.goalUnit)
            await syncCounts()
        }
    }

    /// The new activity, target and days apply at once; this week's logged sessions are kept.
    @discardableResult
    public func save(id: Int, d: PromiseDraft) -> Task<Void, Never> {
        Task {
            guard d.canSave, let days = d.days else { return }
            _ = try? await deps.weeklyGoals.updateGoal(id: id, title: d.name, daysPerWeek: days, targetValue: d.goalTarget, unit: d.goalUnit)
        }
    }

    @discardableResult
    public func remove(_ id: Int) -> Task<Void, Never> {
        Task {
            try? await deps.weeklyGoals.removeGoal(id)
            await syncCounts()
        }
    }

    /// After the set of goals changes, the day's counts follow at once, as after a habit change.
    private func syncCounts() async {
        try? await deps.habits.syncCounts(date: deps.time.todayKey())
    }
}
