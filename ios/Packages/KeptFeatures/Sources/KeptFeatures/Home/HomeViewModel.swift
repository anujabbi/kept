// Port of feature/home/HomeViewModel.kt.

import KeptCore
import KeptData
import Observation

public struct HomeUiState: Equatable, Sendable {
    public var loaded: Bool
    public var today: TodaySummary
    public var sprig: SprigState
    public var lock: LockState?
    public var lockActive: Bool
    /// True once today's give-up time has passed: ticks still work but no longer count (issue #7).
    public var pastDue: Bool
    /// Epoch millis of today's give-up time: a must-do session logged at or after it does not keep the day (story #176).
    public var dueMillis: Int
    public var date: LocalDate
    public var pendingRecapDate: String?
    public var unseenUnlock: GalleryCard?
    /// Lock permissions not granted right now, `RequiredPermissions.lockGate` order; empty means the lock can run.
    public var missingLockPermissions: [PermissionKind]
    public var lastSeven: [(LocalDate, DayRecordEntity?)]
    public var todayRecord: DayRecordEntity?
    /// Show the one-time "you're all set" card above everything else (issue #41).
    public var firstLanding: Bool
    /// Read when the state is built and when the app returns to the front, so the first-landing
    /// card's reminder line reflects the current grant.
    public var notificationsGranted: Bool
    /// The active weekly goals with this week's state (issue #165). They are not habits: `today` does not count them.
    public var weeklyGoals: [WeeklyGoalWeek]

    public init(
        loaded: Bool = false,
        today: TodaySummary = TodaySummary(habits: []),
        sprig: SprigState = SprigState(),
        lock: LockState? = nil,
        lockActive: Bool = false,
        pastDue: Bool = false,
        dueMillis: Int = Int.max,
        date: LocalDate = TimeSource.system.today(),
        pendingRecapDate: String? = nil,
        unseenUnlock: GalleryCard? = nil,
        missingLockPermissions: [PermissionKind] = [],
        lastSeven: [(LocalDate, DayRecordEntity?)] = [],
        todayRecord: DayRecordEntity? = nil,
        firstLanding: Bool = false,
        notificationsGranted: Bool = true,
        weeklyGoals: [WeeklyGoalWeek] = []
    ) {
        self.loaded = loaded
        self.today = today
        self.sprig = sprig
        self.lock = lock
        self.lockActive = lockActive
        self.pastDue = pastDue
        self.dueMillis = dueMillis
        self.date = date
        self.pendingRecapDate = pendingRecapDate
        self.unseenUnlock = unseenUnlock
        self.missingLockPermissions = missingLockPermissions
        self.lastSeven = lastSeven
        self.todayRecord = todayRecord
        self.firstLanding = firstLanding
        self.notificationsGranted = notificationsGranted
        self.weeklyGoals = weeklyGoals
    }

    public var form: SprigForm { sprig.form }
    public var nextForm: SprigForm? { SprigForm.next(form) }
    public var daysToNext: Int? { nextForm.map { $0.streakThreshold - sprig.streakDays } }

    /// What the sky, the headline and Sprig count: the habits plus each weekly goal's must-do
    /// session still holding today (story #175), so Home never says "Promise kept. Apps are open."
    /// while the lock is waiting on a session. With no must-do session it is the habits alone.
    /// After the give-up time a must-do session that was not logged in time holds nothing, but
    /// the day is missed, so Home does not say "Promise kept." for it either (story #176).
    public var day: HomeDay {
        HomeDay.of(
            habitsTotal: today.total, habitsDone: today.done, habitsAllDoneOnTime: today.allDoneOnTime,
            weeklyLeft: WeeklyHold.left(weeks: weeklyGoals.map(\.week), pastDue: pastDue),
            weeklyMissed: WeeklyHold.missed(loggedAt: weeklyGoals.mustDoLoggedAt(), pastDue: pastDue, dueMillis: dueMillis)
        )
    }

    // Written out because a tuple is not `Equatable`, so the list of them is not either.
    public static func == (a: HomeUiState, b: HomeUiState) -> Bool {
        a.loaded == b.loaded && a.today == b.today && a.sprig == b.sprig && a.lock == b.lock && a.lockActive == b.lockActive
            && a.pastDue == b.pastDue && a.dueMillis == b.dueMillis && a.date == b.date && a.pendingRecapDate == b.pendingRecapDate
            && a.unseenUnlock == b.unseenUnlock && a.missingLockPermissions == b.missingLockPermissions
            && a.lastSeven.elementsEqual(b.lastSeven, by: ==) && a.todayRecord == b.todayRecord && a.firstLanding == b.firstLanding
            && a.notificationsGranted == b.notificationsGranted && a.weeklyGoals == b.weeklyGoals
    }
}

@MainActor @Observable
public final class HomeViewModel {
    public private(set) var state = HomeUiState()

    private let deps: Dependencies

    public init(deps: Dependencies) {
        self.deps = deps
    }

    /// Follows the store until cancelled; the screen calls it from `.task`.
    ///
    /// The two permission answers are asked on every emission, as Android reads them, and again by
    /// `refreshPermissions()` when the app returns to the front: asking is `async` on iPhone, so
    /// it cannot be done while the state is being put together.
    ///
    /// The state is also put together again every minute. `lockActive` and `pastDue` are read off
    /// the clock, and on Android the lock's state arrives afresh each minute, which is what moves
    /// them past the edges of the lock window while Home stays open. The iPhone store reports its
    /// lock state only when it changes, so Home keeps the minute itself.
    public func run() async {
        let core = combineLatest(
            deps.habits.observeToday(), deps.sprig.state(), deps.lock.observeState(), deps.prefs.settings(), deps.time.observeToday(),
            deps.time.ticker(60_000)
        )
        let rest = combineLatest(
            deps.sprig.unseenUnlocks(), deps.days.observeLastSeven(), deps.days.observeToday(), deps.weeklyGoals.observeThisWeek()
        )
        let time = deps.time
        for await (core, rest) in combineLatest(core, rest) {
            let (today, sprig, lock, settings, date, _) = core
            let (unseen, seven, todayRecord, weekly) = rest
            let permissions = await currentPermissions()
            state = HomeUiState(
                loaded: true, today: today, sprig: sprig, lock: lock,
                lockActive: lock.isLockActiveNow(now: time.now(), localTime: time.localTime()),
                // Same rule the rollover uses, wrapping windows included.
                pastDue: GiveUpTime.isPastDue(minuteOfDay: time.minuteOfDay(), lockFromMinute: settings.lockFromMinute, dueMinute: settings.dueMinute),
                dueMillis: GiveUpTime.instantFor(date: date, lockFromMinute: settings.lockFromMinute, dueMinute: settings.dueMinute, zone: time.zone()).toEpochMilli(),
                date: date, pendingRecapDate: settings.pendingRecapDate,
                unseenUnlock: unseen.first,
                missingLockPermissions: permissions.missing,
                lastSeven: seven,
                todayRecord: todayRecord,
                firstLanding: settings.firstLandingPending,
                notificationsGranted: permissions.notifications,
                weeklyGoals: weekly
            )
        }
    }

    public func complete(_ habitId: Int) {
        Task { _ = try? await deps.actions.complete(habitId: habitId) }
    }

    public func undo(_ habitId: Int) {
        Task { _ = try? await deps.actions.undo(habitId) }
    }

    /// `path` is what the camera saved; the store keeps the file's name (see `ProofFiles`).
    public func completeWithPhoto(habitId: Int, path: String) {
        let name = path.split(separator: "/").last.map(String.init) ?? path
        Task { _ = try? await deps.actions.complete(habitId: habitId, photoPath: name) }
    }

    /// Logs today's session of a weekly goal. One session a day counts: the repository stores
    /// nothing on a second call, so a double tap cannot count twice. Through `HabitActions`, as a
    /// habit tick goes: on a must-do day the session can be what finishes the day (story #176).
    public func logWeekly(_ goalId: Int) {
        Task { _ = try? await deps.actions.logWeekly(goalId) }
    }

    public func undoWeekly(_ goalId: Int) {
        Task { _ = try? await deps.actions.undoWeekly(goalId) }
    }

    /// Opens the rollover recap if one is still pending in storage, and takes it so it opens once.
    ///
    /// `HomeUiState.pendingRecapDate` only says when to ask. It cannot be the answer: `state`
    /// stops being updated when Home leaves the screen and keeps its last value, and a Home that
    /// comes back and leaves for the recap straight away is stopped again before it reads a newer
    /// one. Opening on that remembered date reopened the recap on every return to Home, so after
    /// more than five seconds on "Sprig is now …" Done and Back did nothing (issue #188).
    public func openPendingRecap(_ open: @escaping @MainActor (String) -> Void) {
        Task {
            if let date = try? await deps.prefs.claimPendingRecap() { open(date) }
        }
    }

    /// The first-landing card is gone for good: "Got it" was tapped, or Home stopped being shown
    /// (issue #41). The write is not tied to the screen: when Home stops because the app is going
    /// away, it must still land or the card comes back on the next launch.
    public func firstLandingSeen() {
        guard state.firstLanding else { return }
        Task {
            try? await deps.prefs.updateSettings { settings in
                var seen = settings
                seen.firstLandingPending = false
                return seen
            }
        }
    }

    /// Asks again whether the lock's permissions and notifications are granted. The screen calls
    /// it when the app returns to the front, where they may have been changed in Settings.
    public func refreshPermissions() {
        Task {
            let permissions = await currentPermissions()
            guard state.loaded else { return }
            state.missingLockPermissions = permissions.missing
            state.notificationsGranted = permissions.notifications
        }
    }

    private func currentPermissions() async -> (missing: [PermissionKind], notifications: Bool) {
        (await deps.permissions.missing(RequiredPermissions.lockGate), await deps.permissions.granted(.notifications))
    }
}
