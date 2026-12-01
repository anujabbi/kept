// Port of feature/celebration/CelebrationViewModel.kt.

import KeptAnalytics
import KeptCore
import KeptData
import Observation

public struct CelebrationUiState: Equatable, Sendable {
    /// Today's moment is waiting to be shown in KEPT.
    public var due: Bool
    public var form: SprigForm
    public var streakDays: Int

    public init(due: Bool = false, form: SprigForm = .sprig, streakDays: Int = 0) {
        self.due = due
        self.form = form
        self.streakDays = streakDays
    }
}

/// Shows the "Promise kept." moment in KEPT once per finished day (issue #9, #130).
///
/// The trigger is `Settings.celebrationPendingDate`, written by `HabitActions` when the last habit
/// is ticked in time in KEPT or from a notification. Going through storage rather than an
/// in-memory signal is what makes the notification path work: the day can be finished from a
/// "Mark done" button with no UI alive, and the moment is still waiting the next time KEPT is
/// opened. A day whose moment already played (on the Locked screen, issue #130) is not due.
///
/// On a must-do day the promise is the habits and the session (issue #165, story #176): the
/// moment is left pending only once both are done in time, and it is not due while a must-do
/// session is unlogged, or after one was missed (not logged before the give-up time).
///
/// Whether the moment is up, and whether its intro has played, live here for as long as the host
/// is on screen, where Android keeps them in a `SavedStateHandle` to survive a rotation.
@MainActor @Observable
public final class CelebrationViewModel {
    public private(set) var state = CelebrationUiState()

    /// The moment is on screen.
    public private(set) var showing = false

    private var introPlayed = false
    private let deps: Dependencies

    public init(deps: Dependencies) {
        self.deps = deps
    }

    /// Follows the store until cancelled; the host calls it from `.task`.
    public func run() async {
        let time = deps.time
        let streams = combineLatest(
            deps.prefs.settings(), deps.habits.observeToday(), deps.sprig.state(), deps.time.observeToday(), deps.weeklyGoals.observeThisWeek()
        )
        for await (settings, today, sprigState, date, weekly) in streams {
            let pastDue = GiveUpTime.isPastDue(minuteOfDay: time.minuteOfDay(), lockFromMinute: settings.lockFromMinute, dueMinute: settings.dueMinute)
            let weeklyLeft = WeeklyHold.left(weeks: weekly.map(\.week), pastDue: pastDue)
            let dueMillis = GiveUpTime.instantFor(date: date, lockFromMinute: settings.lockFromMinute, dueMinute: settings.dueMinute, zone: time.zone()).toEpochMilli()
            let weeklyMissed = WeeklyHold.missed(loggedAt: weekly.mustDoLoggedAt(), pastDue: pastDue, dueMillis: dueMillis)
            // Only today's celebration: a pending one left over from yesterday is stale, and the
            // rollover recap is the right thing to show for that day instead.
            state = CelebrationUiState(
                due: weeklyLeft == 0 && weeklyMissed == 0
                    && MomentRules.dueInKept(
                        pendingDate: settings.celebrationPendingDate, shownDate: settings.celebrationShownDate,
                        today: date.description, allDoneOnTime: today.allDoneOnTime
                    ),
                form: sprigState.form,
                streakDays: sprigState.streakDays
            )
        }
    }

    /// Its pop, ring and petals have not played yet in this showing.
    public var introPending: Bool { !introPlayed }

    public func introStarted() {
        introPlayed = true
    }

    /// Today's moment is due: claim it and put it up. It counts as shown from the moment it opens,
    /// not when it closes: leaving it pending until dismissal meant a process death mid-animation
    /// replayed the whole thing on next open. If the Locked screen claimed it first, nothing shows.
    public func begin() {
        Task {
            if showing { return }
            guard (try? await deps.actions.claimMoment()) == true else { return }
            introPlayed = false
            showing = true
            // A full-screen moment over whatever tab is open, so it is a screen in its own right even
            // though it is not a destination (issue #10).
            deps.analytics.screen(name: Screens.celebration)
        }
    }

    /// "Tap to carry on".
    public func dismiss() {
        showing = false
    }
}
