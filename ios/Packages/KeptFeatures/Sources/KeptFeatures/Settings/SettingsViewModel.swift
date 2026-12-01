// Port of feature/settings/SettingsViewModel.kt.

import KeptAccount
import KeptAnalytics
import KeptCore
import KeptData
import Observation

public struct SettingsUi: Equatable, Sendable {
    public var settings: Settings
    public var habits: [HabitEntity]
    /// The exceptions to the lock: on iPhone one selection and its size, not a list of apps.
    public var exceptions: LockExceptions
    public var sprig: SprigState
    public var history: [DayRecordEntity]
    public var breaksThisWeek: Int
    /// False until the first read: the promise waits for it rather than open on an empty list.
    public var loaded: Bool

    public init(
        settings: Settings = Settings(),
        habits: [HabitEntity] = [],
        exceptions: LockExceptions = LockExceptions(),
        sprig: SprigState = SprigState(),
        history: [DayRecordEntity] = [],
        breaksThisWeek: Int = 0,
        loaded: Bool = false
    ) {
        self.settings = settings
        self.habits = habits
        self.exceptions = exceptions
        self.sprig = sprig
        self.history = history
        self.breaksThisWeek = breaksThisWeek
        self.loaded = loaded
    }
}

// `PickableApp`, `pickableApps` and `orderForPicker` have no counterpart: an iPhone cannot list the
// installed apps. Apple's picker chooses the exceptions and hands back one opaque selection.

/// `h` with what Edit habit changed (issue #134). Its id, order and history stay.
public func editedHabit(h: HabitEntity, d: HabitDraft) -> HabitEntity {
    var edited = h
    edited.title = d.name
    edited.iconKey = d.name == h.title ? h.iconKey : d.iconKey
    edited.proofType = d.proof
    edited.targetValue = d.savedTarget
    edited.unit = d.savedUnit
    return edited
}

/// A lock-affecting settings change (issue #1), snake_case matching the PostHog `setting` property.
public enum LockAffectingSetting: CaseIterable, Sendable {
    case lockWindow, habitRemoved, exceptionOn, nightLock, weeklyGoal, promiseSwitch

    public var eventValue: String {
        switch self {
        case .lockWindow: AnalyticsValues.Setting.lockWindow
        case .habitRemoved: AnalyticsValues.Setting.habitRemoved
        case .exceptionOn: AnalyticsValues.Setting.exceptionOn
        case .nightLock: AnalyticsValues.Setting.nightLock
        case .weeklyGoal: AnalyticsValues.Setting.weeklyGoal
        case .promiseSwitch: AnalyticsValues.Setting.promiseSwitch
        }
    }
}

/// Which locks are holding the phone right now. A guarded change asks only while the lock it would
/// open is one of them (issue #164): during night lockdown alone, moving the give-up time or
/// removing a habit opens nothing, so it is not asked about.
///
/// `mustDoGoals` are the weekly goals whose must-do session is not logged today (issue #165).
/// One of them holds the lock while the daily lock is in force (`weeklyGoalHolds`), and only then
/// is lowering or deleting it asked about.
public struct LockHold: Equatable, Sendable {
    public var daily: Bool
    public var night: Bool
    public var mustDoGoals: Set<Int>

    public init(daily: Bool = false, night: Bool = false, mustDoGoals: Set<Int> = []) {
        self.daily = daily
        self.night = night
        self.mustDoGoals = mustDoGoals
    }

    public var any: Bool { daily || night }

    public func weeklyGoalHolds(_ goalId: Int) -> Bool { daily && mustDoGoals.contains(goalId) }
}

/// A guarded change waiting on the user to confirm it while a lock is active. It holds the change
/// itself, a closure, so unlike the other state types it is neither `Equatable` nor `Sendable`.
public struct PendingLockChange {
    public var setting: LockAffectingSetting
    public var message: String
    public var apply: () -> Void

    public init(setting: LockAffectingSetting, message: String, apply: @escaping () -> Void) {
        self.setting = setting
        self.message = message
        self.apply = apply
    }
}

/// Settings and its pages. Android's `Context`, installed-apps source, allowlist resolver, work
/// scheduler and reminder poster have no counterpart: everything comes from `Dependencies`, and
/// where Android reschedules its workers this calls `Dependencies.stateChanged()`.
@MainActor @Observable
public final class SettingsViewModel {
    public private(set) var state = SettingsUi()

    /// Re-checked every 30s in addition to whenever the underlying lock state changes (issue #1).
    public private(set) var lockHold = LockHold()

    /// Who is signed in, for the "Sign in with Google" row (#193).
    public private(set) var account: AccountState

    /// The sign-in rows' state and their error line. Kotlin's `signIn`: renamed because Swift does
    /// not let a property share its name with the `signIn()` function.
    public private(set) var signInState: SignInUi = .idle

    /// iPhone only: true when the sign-in running (or last run) was Apple's, so its row is the one
    /// that reads "Signing in…".
    public private(set) var signingInWithApple = false

    /// True while a sign out runs (#194); a second tap meanwhile does nothing.
    public private(set) var signingOut = false

    /// Delete account (#195): busy while it runs, then the line it leaves under the group.
    public private(set) var delete: DeleteUi = .idle

    public private(set) var pendingLockChange: PendingLockChange?

    /// iPhone only. The exceptions page sets it while it is on screen: a change to the stored
    /// exceptions is then reported as `exception_added` or `exception_removed`, by whether there
    /// are more or fewer of them. Which app is never reported.
    @ObservationIgnored public var reportsExceptions = false

    @ObservationIgnored private let deps: Dependencies

    public init(deps: Dependencies) {
        self.deps = deps
        account = deps.accounts.current
    }

    public var permissions: any PermissionsSource { deps.permissions }

    /// Follows the stores until cancelled; the screen calls it from `.task`.
    public func run() async {
        async let ui: Void = collectState()
        async let hold: Void = collectLockHold()
        async let who: Void = collectAccount()
        _ = await (ui, hold, who)
    }

    private func collectState() async {
        let streams = combineLatest(
            deps.prefs.settings(), deps.habits.observeHabits(), deps.lock.observeExceptions(), deps.sprig.state(),
            deps.days.observeHistory(45), deps.lock.observeBreaksThisWeek()
        )
        for await (s, h, e, sp, hist, b) in streams {
            if reportsExceptions, state.loaded, e.count != state.exceptions.count {
                // Which app was excepted is never reported. "No name, no email, never which apps you
                // use" is what the Settings toggle, the README and the privacy policy all promise
                // (issue #10).
                deps.analytics.capture(event: e.count > state.exceptions.count ? AnalyticsEvents.exceptionAdded : AnalyticsEvents.exceptionRemoved)
            }
            state = SettingsUi(settings: s, habits: h, exceptions: e, sprig: sp, history: hist, breaksThisWeek: b.count, loaded: true)
        }
    }

    private func collectLockHold() async {
        for await (s, _) in combineLatest(deps.lock.observeState(), deps.time.ticker(30_000)) {
            lockHold = LockHold(
                daily: s.isDailyLockActiveNow(now: deps.time.now(), localTime: deps.time.localTime()),
                night: s.isNightLockActiveNow(now: deps.time.now(), localTime: deps.time.localTime()),
                mustDoGoals: Set(s.weeklyMustDo.map(\.id))
            )
        }
    }

    private func collectAccount() async {
        for await who in deps.accounts.account() { account = who }
    }

    /// Runs Google's sheet; a tap while a sheet is open does nothing.
    public func signIn() {
        startSignIn(apple: false) { await $0.signInWithGoogle() }
    }

    /// iPhone only: runs the Sign in with Apple sheet, under the same rules as `signIn`.
    public func signInWithApple() {
        startSignIn(apple: true) { await $0.signInWithApple() }
    }

    private func startSignIn(apple: Bool, _ attempt: @escaping @Sendable (any AccountRepository) async -> SignInResult) {
        if signInState == .busy { return }
        signInState = .busy
        signingInWithApple = apple
        clearDeleted()
        let accounts = deps.accounts
        Task { signInState = await attempt(accounts).toUi() }
    }

    /// Signs out (#194), after the user confirmed it. Busy until the account has left signed in, so
    /// "Sign out" never flashes back before the group turns into "Sign in with Google".
    public func signOut() {
        if signingOut || delete == .busy { return }
        signingOut = true
        signInState = .idle
        delete = .idle
        Task {
            await deps.accounts.signOut()
            await leftSignedIn(withinMillis: 2_000)
            signingOut = false
        }
    }

    /// Deletes the account (#195), after the user confirmed it. The server call and the local
    /// sign-out run in a task of their own, so leaving Settings midway cannot split them. Busy until
    /// the account has left signed in, so "Delete account" never flashes back before the group
    /// turns into "Sign in with Google".
    public func deleteAccount() {
        if delete == .busy || signingOut { return }
        delete = .busy
        signInState = .idle
        Task {
            let result = await deps.accounts.deleteAccount()
            if result == .success { await leftSignedIn(withinMillis: 2_000) }
            delete = result.toUi()
        }
    }

    /// Waits until the account is no longer signed in, for at most `withinMillis`, then shows the
    /// account as it is: the rows this view model's busy flags guard change in the same frame.
    private func leftSignedIn(withinMillis: Int) async {
        let accounts = deps.accounts
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                for await who in accounts.account() {
                    if case .signedIn = who { continue }
                    return
                }
            }
            group.addTask { try? await Task.sleep(for: .milliseconds(withinMillis)) }
            await group.next()
            group.cancelAll()
        }
        account = accounts.current
    }

    /// The user left the Settings tab: "Your account was deleted." goes (#195, item 4).
    public func clearDeleted() {
        if delete == .deleted { delete = .idle }
    }

    /// iPhone only. Opening Apple's picker can add an exception, which opens an app early during
    /// an active lock (issue #1): it asks first. `open` shows the picker.
    public func requestChangeExceptions(_ open: @escaping () -> Void) {
        self.guard(setting: .exceptionOn, message: exceptionsWhileLocked, held: { $0.any }, action: open)
    }

    @discardableResult
    public func setLockWindow(from: Int, due: Int) -> Task<Void, Never> {
        Task {
            try? await deps.prefs.updateSettings { s in
                var changed = s
                changed.lockFromMinute = from
                changed.dueMinute = due
                return changed
            }
            await deps.stateChanged()
        }
    }

    /// Set in a lock window editor. Moving the give-up time or lock start opens apps early during
    /// an active lock (issue #1); each editor asks in its own words, and a Set that changes nothing
    /// saves nothing and asks nothing (issue #154). `from` and `due` are the window saved now.
    public func requestSetLockWindow(field: LockWindowField, picked: Int, from: Int, due: Int) {
        guard let edit = LockWindowEdit.of(field: field, picked: picked, from: from, due: due) else { return }
        self.guard(setting: .lockWindow, message: edit.confirm) { self.setLockWindow(from: edit.from, due: edit.due) }
    }

    /// A change in the Night lockdown group (issue #164). While night lockdown is holding the phone,
    /// one that can open it (off, a later start, an earlier end) asks first, in its own words; any
    /// other applies at once. Nil is a change with nothing to store: see `NightEdit`.
    public func requestNightEdit(_ edit: NightEdit?) {
        guard let edit else { return }
        let apply = { _ = self.setNightLock(edit.result) }
        if let confirm = edit.confirm {
            self.guard(setting: .nightLock, message: confirm, held: { $0.night }, action: apply)
        } else {
            apply()
        }
    }

    private func setNightLock(_ n: NightSetting) -> Task<Void, Never> {
        Task {
            try? await deps.prefs.updateSettings { s in
                var changed = s
                changed.nightLockEnabled = n.enabled
                changed.nightFromMinute = n.fromMinute
                changed.nightUntilMinute = n.untilMinute
                return changed
            }
        }
    }

    @discardableResult
    public func setBreakDuration(_ min: Int) -> Task<Void, Never> {
        Task {
            try? await deps.prefs.updateSettings { s in
                var changed = s
                changed.breakDurationMin = min
                return changed
            }
        }
    }

    /// Switching reminders off cancels the pending ones, but a reminder already delivered keeps its
    /// live "Mark done" buttons until something takes it down (issue #9).
    @discardableResult
    public func setReminders(_ on: Bool) -> Task<Void, Never> {
        Task {
            try? await deps.prefs.updateSettings { s in
                var changed = s
                changed.remindersEnabled = on
                return changed
            }
            await deps.stateChanged()
            if !on { await deps.reminders.clear() }
        }
    }

    /// At the limit nothing is added and nothing is reported (issue #134). The write outlives the
    /// page: Add and Edit habit close as soon as they save.
    @discardableResult
    public func addHabit(title: String, iconKey: String, proof: ProofType, target: Int, unit: String) -> Task<Void, Never> {
        Task {
            let added = try? await deps.habits.addHabitWithinLimit(title: title, iconKey: iconKey, proofType: proof, targetValue: target, unit: unit)
            if added != nil {
                await syncCounts()
                deps.analytics.capture(
                    event: AnalyticsEvents.habitAdded,
                    properties: [AnalyticsProperties.proofType: proof == .photo ? AnalyticsValues.ProofType.photo : AnalyticsValues.ProofType.manual]
                )
            }
        }
    }

    /// Add a habit (issue #134): the icon is chosen from the name.
    @discardableResult
    public func addHabit(_ d: HabitDraft) -> Task<Void, Never> {
        addHabit(title: d.name, iconKey: d.iconKey, proof: d.proof, target: d.savedTarget, unit: d.savedUnit)
    }

    @discardableResult
    public func updateHabit(_ h: HabitEntity) -> Task<Void, Never> {
        Task { try? await deps.habits.updateHabit(h) }
    }

    /// Edit habit (issue #134). A renamed habit gets the icon for its new name; otherwise it keeps its own.
    @discardableResult
    public func saveHabit(h: HabitEntity, d: HabitDraft) -> Task<Void, Never> {
        updateHabit(editedHabit(h: h, d: d))
    }

    @discardableResult
    public func removeHabit(_ id: Int) -> Task<Void, Never> {
        Task {
            try? await deps.habits.removeHabit(id)
            await syncCounts()
            deps.analytics.capture(event: AnalyticsEvents.habitRemoved)
        }
    }

    /// Removing the last undone habit opens apps early during an active lock (issue #1).
    public func requestRemoveHabit(id: Int, onRemoved: @escaping () -> Void = {}) {
        self.guard(setting: .habitRemoved, message: HabitsCopy.removeWhileLocked) {
            self.removeHabit(id)
            onRemoved()
        }
    }

    /// Every day → some days a week (#236): habit `habitId` becomes the weekly goal `d`. While the
    /// daily lock holds and the switch would open apps today (`PromiseSwitch.opensLock`) it asks
    /// first; Cancel changes nothing and never runs `onSaved`. Otherwise, or once confirmed, the
    /// switch is written and `onSaved` runs.
    public func requestToWeekly(habitId: Int, d: PromiseDraft, onSaved: @escaping () -> Void) {
        guard let days = d.days else { return }
        Task {
            let opens = (try? await deps.promises.toWeeklyOpens(habitId: habitId, days: days)) ?? false
            self.guard(setting: .promiseSwitch, message: PromiseSwitch.toWeeklyWhileLocked, held: { $0.daily && opens }) {
                Task {
                    _ = try? await self.deps.promises.toWeekly(habitId: habitId, d: d)
                    await self.syncCounts()
                }
                onSaved()
            }
        }
    }

    /// Some days a week → every day (#236): goal `goalId` becomes the daily habit `d`. It never opens the lock, so it never asks.
    @discardableResult
    public func toDaily(goalId: Int, d: PromiseDraft) -> Task<Void, Never> {
        Task {
            _ = try? await deps.promises.toDaily(goalId: goalId, d: d)
            await syncCounts()
        }
    }

    /// What saving weekly goal `goalId` with `newDays` a week (it has `savedDays` now), or
    /// deleting it (`newDays` nil), has to ask first: the lock-change question while the goal
    /// holds the lock and the change can open it, else nil (issue #165, Edge cases).
    public func weeklyGoalConfirm(goalId: Int, savedDays: Int, newDays: Int?) -> String? {
        WeeklyGoalLockEdit.confirm(holdsLock: lockHold.weeklyGoalHolds(goalId), savedDays: savedDays, newDays: newDays)
    }

    /// Saves or deletes a weekly goal (`action`) through the lock-change confirm: lowering or
    /// deleting a goal that holds the lock right now asks first, in its own words; raising it,
    /// renaming it, or any change to a goal that does not hold the lock applies at once.
    public func requestWeeklyGoalChange(goalId: Int, savedDays: Int, newDays: Int?, action: @escaping () -> Void) {
        if let confirm = weeklyGoalConfirm(goalId: goalId, savedDays: savedDays, newDays: newDays) {
            self.guard(setting: .weeklyGoal, message: confirm, held: { $0.weeklyGoalHolds(goalId) }, action: action)
        } else {
            action()
        }
    }

    /// Runs `action` immediately unless the lock it would open is holding right now (`held`; the
    /// daily habit lock unless said otherwise), in which case it is kept until the user confirms
    /// via `confirmPendingLockChange` (issue #1). No cost, no delay: this is friction and
    /// self-awareness, not enforcement.
    private func `guard`(
        setting: LockAffectingSetting,
        message: String,
        held: (LockHold) -> Bool = { $0.daily },
        action: @escaping () -> Void
    ) {
        if held(lockHold) {
            pendingLockChange = PendingLockChange(setting: setting, message: message, apply: action)
        } else {
            action()
        }
    }

    public func confirmPendingLockChange() {
        guard let pending = pendingLockChange else { return }
        pendingLockChange = nil
        deps.analytics.capture(event: AnalyticsEvents.settingsChangedDuringLock, properties: [AnalyticsProperties.setting: pending.setting.eventValue])
        pending.apply()
    }

    public func cancelPendingLockChange() {
        pendingLockChange = nil
    }

    /// One Grant tap, answered (issue #10).
    public func reportPermissionAnswer(kind: PermissionKind, granted: Bool) {
        deps.analytics.capture(
            event: granted ? AnalyticsEvents.permissionGranted : AnalyticsEvents.permissionDenied,
            properties: [AnalyticsProperties.permission: kind.eventValue]
        )
    }

    /// "Send anonymous usage data" (issue #10). The preference is stored first so the switch and the
    /// next cold start agree, then the wrapper reports the change and mutes or unmutes itself.
    @discardableResult
    public func setAnalyticsEnabled(_ on: Bool) -> Task<Void, Never> {
        Task {
            try? await deps.prefs.updateSettings { s in
                var changed = s
                changed.analyticsEnabled = on
                return changed
            }
            deps.analytics.setEnabled(on)
        }
    }

    /// Android restarts its lock service here; the iPhone brings the shields and the reminders in
    /// line with what is stored.
    @discardableResult
    public func restartService() -> Task<Void, Never> {
        Task { await deps.stateChanged() }
    }

    /// After the set of habits changes, the day's counts follow at once. Android's 15-minute
    /// watchdog does this as a side effect; the iPhone has no watchdog.
    private func syncCounts() async {
        try? await deps.habits.syncCounts(date: deps.time.todayKey())
    }
}

/// iPhone only: the lock-change confirm's question before Apple's picker opens during a lock.
/// Android asks per app ("Adding Spotify as an exception opens it early"); the iPhone cannot name
/// the app, and only learns what was picked once the picker has closed.
let exceptionsWhileLocked = "Your apps are locked right now. Adding an app as an exception opens it early. Still add one?"
