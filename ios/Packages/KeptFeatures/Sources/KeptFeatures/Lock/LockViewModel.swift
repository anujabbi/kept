// Port of feature/lock/LockViewModel.kt.

import Foundation
import KeptAnalytics
import KeptCore
import KeptData
import Observation

public struct LockUi: Equatable, Sendable {
    public var loaded: Bool
    public var lock: LockState?
    public var sprig: SprigState
    public var lockActive: Bool
    /// Whether the lock this screen was opened for still holds. On Android it is asked for the app
    /// the screen covers, which stops being blocked the moment it is made an exception (issue #4).
    /// The iPhone screen covers no one app, so it is the lock itself.
    public var blockedStillLocked: Bool
    public var breaking: Bool
    /// Which lock is holding the phone, or nil when none is (issue #164).
    public var reason: LockReason?
    /// Which showing of the lock screen this state was computed for (`LockViewModel.onShown`). A
    /// state from an earlier showing is stale (issue #127): see `forShowing`.
    public var showing: Int

    public init(
        loaded: Bool = false,
        lock: LockState? = nil,
        sprig: SprigState = SprigState(),
        lockActive: Bool = true,
        blockedStillLocked: Bool = true,
        breaking: Bool = false,
        reason: LockReason? = nil,
        showing: Int = 0
    ) {
        self.loaded = loaded
        self.lock = lock
        self.sprig = sprig
        self.lockActive = lockActive
        self.blockedStillLocked = blockedStillLocked
        self.breaking = breaking
        self.reason = reason
        self.showing = showing
    }

    /// Locked, open (every habit done in time, issue #127) or gone. Read from one emission, so the
    /// screen can never show the open state for a reason `shouldDismiss` disagrees with.
    public var mode: LockMode {
        LockMode.of(
            loaded: loaded, lockActive: lockActive, blockedStillLocked: blockedStillLocked, allDoneOnTime: finishedToday,
            night: night, weeklyMustDoIncomplete: !weeklyMustDo.isEmpty
        )
    }

    /// The weekly goals whose must-do session is not logged today: each one holds the daily lock (issue #165).
    public var weeklyMustDo: [WeeklyGoalWeek] { lock?.weeklyMustDo ?? [] }

    /// Which face the screen shows: night lockdown's, the habits list, or the weekly variant when
    /// a must-do session is the only thing holding the lock.
    public var kind: LockScreenKind {
        LockScreenKind.of(night: night, habitsIncomplete: lock?.habitsIncomplete == true, weeklyMustDoIncomplete: !weeklyMustDo.isEmpty)
    }

    /// The goal the weekly variant is about: the first one still holding. With two must-do goals
    /// on one day, marking the first done brings up the second.
    public var weeklyGoal: WeeklyGoalWeek? { kind == .weekly ? weeklyMustDo.first : nil }

    /// What the weekly variant shows, or nil on the other faces.
    public var weekly: WeeklyLockScreen? {
        weeklyGoal.map {
            WeeklyLockScreen.of(
                activity: $0.goal.title, week: $0.week, daysPerWeek: $0.goal.daysPerWeek,
                goalTarget: WeeklyGoalCopy.target(value: $0.goal.targetValue, unit: $0.goal.unit)
            )
        }
    }

    /// The "This week" rows of the habits list: every goal whose today is a must-do day, logged
    /// or not, so a session logged there stays as a done row that holding undoes, as a habit does.
    public var weeklyRows: [WeeklyGoalWeek] { kind == .habits ? (lock?.weekly ?? []).filter(\.week.todayCounts) : [] }

    /// Night lockdown is what holds the phone (issue #164): the screen shows its night variant, with
    /// no habit list and no open state, and a finished day does not open it.
    public var night: Bool { reason == .night }

    /// When night lockdown ends, as a minute of the day, for "Apps open at 7:00 am."
    public var nightUntilMinute: Int { lock?.settings.nightUntilMinute ?? NightWindow.defaultUntil }

    /// True once the lock screen has nothing left to cover and should get out of the way.
    public var shouldDismiss: Bool { mode == .dismiss }

    /// The day was finished in time: the screen turns gold and offers its one button.
    public var open: Bool { mode == .open }

    /// The lock lifted because the day was finished in time, not a break, exception or the window closing (issue #9).
    public var finishedToday: Bool { lock?.today.allDoneOnTime == true }

    /// This state if it was computed for `showing`, else a blank, not-yet-loaded one. A lock screen
    /// left in its gold open state stays where it was; when it is shown again, maybe the next
    /// day, the last state it held must not flash up before today's arrives.
    public func forShowing(_ showing: Int) -> LockUi { self.showing == showing ? self : LockUi(showing: showing) }

    public var remaining: Int { lock?.today.remaining ?? 0 }
    public var dueLabel: String { lock?.settings.dueMinute.minuteOfDayLabel() ?? "" }
    public var breaksLeft: Int { lock?.breaksRemaining ?? 0 }
    public var overCap: Bool { lock?.nextBreakOverCap ?? false }
    public var breakMinutes: Int { lock?.settings.breakDurationMin ?? 30 }
}

/// The view model of the Locked screen. Android's `SavedStateHandle`, and with it the package and
/// label of the app the lock screen covers, have no counterpart: the iPhone screen is a page of
/// KEPT and covers no app. What Android keeps in the saved state for the "Promise kept" moment is
/// kept here, for as long as the screen is; the break's start is kept on disk (`BreakTimer`).
@MainActor @Observable
public final class LockViewModel {
    @ObservationIgnored private let deps: Dependencies

    public private(set) var state = LockUi()

    /// Which showing of the lock screen this is: bumped each time the screen is shown again
    /// (`onShown`). It lives only here, so it can never disagree with the states below, and the
    /// screen's very next frame drops the last showing's state, before the streams catch up.
    public private(set) var showing = 0

    @ObservationIgnored private var showings: AsyncStream<Int>.Continuation?

    private var held: LockUi?

    /// The break screen (issue #128): whether it is up, its countdown and Sprig's one-time rise. Kept
    /// here rather than in the view, so a screen built again keeps the page and the countdown going.
    public let breakTimer: BreakTimer

    /// `saved` is where the break's start is kept between launches.
    public convenience init(deps: Dependencies, saved: any BreakTimerStore = DefaultsBreakTimerStore()) {
        let time = deps.time
        self.init(deps: deps, breakTimer: BreakTimer(saved: saved, wallMs: { time.nowMillis() }))
    }

    /// With a break timer on a clock of the caller's, for tests.
    init(deps: Dependencies, breakTimer: BreakTimer) {
        self.deps = deps
        self.breakTimer = breakTimer
    }

    /// Follows the lock for as long as the screen is up: one collection per showing, so a new
    /// showing starts from what the store says now.
    public func run() async {
        let (numbers, input) = AsyncStream<Int>.makeStream(bufferingPolicy: .bufferingNewest(1))
        showings = input
        input.yield(showing)
        var collecting: Task<Void, Never>?
        for await n in numbers {
            collecting?.cancel()
            let states = lockUiFlow(
                lockState: deps.lock.observeState(), sprig: deps.sprig.state(), ticker: deps.time.ticker(1_000), time: deps.time, showing: n
            )
            collecting = Task { [weak self] in
                for await ui in states {
                    guard let self, !Task.isCancelled else { return }
                    if ui.showing == self.showing, ui != self.state { self.state = ui }
                }
            }
        }
        collecting?.cancel()
    }

    /// The lock screen was shown again while it was up: recompute everything for it. A break
    /// screen left open on an earlier showing is closed without a "lock_break_cancelled" event,
    /// so the new showing starts on the lock screen and a break taken from it waits its own full
    /// minute (review of PR #141).
    public func onShown() {
        showing += 1
        showings?.yield(showing)
        held = nil
        breakTimer.cancel()
        moment = false
    }

    /// The current state as it may be shown: anything from an earlier showing reads as not loaded
    /// yet. While "Mark today's {activity} done" is being carried out the screen holds the state it
    /// was tapped on (`held`), so the lifted lock's own states do not flash up before the screen closes.
    public func shown(_ live: LockUi) -> LockUi { held ?? live.forShowing(showing) }

    /// "Mark today's {activity} done" on the weekly variant (issue #165): logs today's session and,
    /// if that lifted the lock, calls `openApp`, so one tap leads out of the lock. If something
    /// still holds it (another goal's must-do session, night lockdown) the screen stays and shows
    /// what the lock says now. A goal removed elsewhere logs nothing, and the screen follows the
    /// lock as it is without it. One session a day counts: a second tap stores nothing.
    ///
    /// The write is not tied to the screen, like a habit tick, so it is not cancelled if the
    /// screen goes away.
    public func markWeeklyDone(goalId: Int, openApp: @escaping () -> Void) {
        if held != nil { return }
        held = shown(state)
        let deps = deps
        Task {
            let stays: Bool
            do {
                _ = try await deps.actions.logWeekly(goalId)
                let lock = try await deps.lock.currentState()
                stays = LockPolicy.lockScreenShouldStay(
                    pkg: nil, now: deps.time.now(), localTime: deps.time.localTime(), s: lock.snapshot(hardAllowlist: [], launchable: nil)
                )
            } catch {
                stays = true
            }
            // Left held when the screen closes: it is on its way out, and the lifted lock's own
            // state must not close it a second time.
            if stays { held = nil } else { openApp() }
        }
    }

    /// A "This week" row in the habits list: log or undo today's session, as Home's card does.
    public func logWeekly(_ goalId: Int) {
        let actions = deps.actions
        Task { _ = try? await actions.logWeekly(goalId) }
    }

    public func undoWeekly(_ goalId: Int) {
        let actions = deps.actions
        Task { _ = try? await actions.undoWeekly(goalId) }
    }

    /// True while `markWeeklyDone` is deciding where to go: the lifted lock must not close the screen meanwhile.
    public var openingApp: Bool { held != nil }

    /// Ticks and undos go through `HabitActions`, exactly as on Home, so a tick on the lock screen
    /// counts the same (on time or late, level, recap). The one difference: a day finished here in
    /// time plays its "Promise kept" moment on this screen, before the gold open state, so nothing
    /// is left pending for Home (`momentShown`, issue #130). They are not tied to the screen
    /// (issue #9): the write must not be cancelled if the screen closes.
    public func complete(_ habitId: Int) { tick(habitId: habitId, photoPath: nil) }

    public func completeWithPhoto(habitId: Int, path: String) { tick(habitId: habitId, photoPath: ProofMove.stored(path)) }

    /// A habit tick. While a weekly goal's must-do session still holds the lock (issue #165) a
    /// tick that finishes the habits does not open this screen, so the moment cannot play here:
    /// it is left pending for Home like a day finished there, and nothing is claimed.
    private func tick(habitId: Int, photoPath: String?) {
        let playsHere = shown(state).weeklyMustDo.isEmpty
        if playsHere { beforeTick() }
        let actions = deps.actions
        Task {
            // A throw can come after the tick is stored; either way there is no event to celebrate.
            let event = try? await actions.complete(habitId: habitId, photoPath: photoPath, momentShown: playsHere)
            if playsHere { await afterTick(event) }
        }
    }

    public func undo(_ habitId: Int) {
        let actions = deps.actions
        Task { _ = try? await actions.undo(habitId) }
    }

    /// The tick finished the day in time: take today's moment (it plays once per day across KEPT and
    /// the lock screen) and put it up for this showing. A day finished late gets nothing.
    private func afterTick(_ event: HabitEvent.Completed?) async {
        var claimed = false
        if let event, MomentRules.finishedInTime(allDoneNow: event.allDoneNow, beforeDue: event.beforeDue) {
            claimed = (try? await deps.actions.claimMoment()) ?? false
        }
        let today = deps.time.todayKey()
        // Carried on already today (perhaps while this tick was still in flight): the moment has
        // been seen, so it is not raised again, whatever order two ticks' claims land in.
        if MomentRules.lockRaisesAfterClaim(claimed: claimed, carriedOnDate: carriedOnDate, today: today) {
            moment = true
            deps.analytics.screen(name: Screens.celebration)
        }
        finishing = false
    }

    /// The last habit left is being ticked: the day may be about to finish. Until `afterTick` knows,
    /// the moment stands in for the open state, so the gold open state does not flash up for a
    /// frame before the moment covers it.
    ///
    /// At most once per day, and only while today's moment can still play: not once it has played
    /// (here or on Home, per the stored date), and not for a second finishing tick while the first
    /// one's claim may still be in flight (undo and re-tick right after carrying on, QA on PR #144),
    /// which the view model remembers itself because the stored date may not be written yet.
    public private(set) var finishing = false

    private func beforeTick() {
        let now = shown(state)
        let today = deps.time.todayKey()
        let shownDate = now.lock?.settings.celebrationShownDate
        if MomentRules.lockStandsIn(remaining: now.remaining, shownDate: shownDate, standInDate: standInDate, today: today) {
            standInDate = today
            momentIntroPlayed = false
            finishing = true
        }
    }

    /// The "Promise kept" moment is up (issue #130). A new showing of the lock screen (`onShown`)
    /// takes it down.
    public private(set) var moment = false

    @ObservationIgnored private var momentIntroPlayed = false
    @ObservationIgnored private var standInDate: String?
    @ObservationIgnored private var carriedOnDate: String?

    /// The moment's pop, ring and petals have not played yet: they play once, not again when the screen is built again.
    public var momentIntroPending: Bool { !momentIntroPlayed }

    public func momentIntroStarted() { momentIntroPlayed = true }

    /// "Tap to carry on": the gold open state with its one button shows; today's moment has been seen.
    public func carryOn() {
        carriedOnDate = deps.time.todayKey()
        finishing = false
        moment = false
    }

    /// The Locked screen is its own surface, so the two screens it can show report themselves
    /// through these (issue #10).
    public func reportLockScreenViewed() { deps.analytics.screen(name: Screens.lock) }

    /// "Break the lock": open the break screen and start its minute. Reported once, not each time the screen is built.
    public func startBreak() {
        if breakTimer.start() {
            deps.analytics.capture(event: AnalyticsEvents.lockBreakStarted)
            deps.analytics.screen(name: Screens.break)
        }
    }

    /// "Never mind, go back".
    public func cancelBreak() {
        breakTimer.cancel()
        deps.analytics.capture(event: AnalyticsEvents.lockBreakCancelled)
    }

    /// "Unlock for {minutes} min". `seconds_waited` is how long the break screen was held open before
    /// the unlock was confirmed: the countdown only unlocks the button after a minute, so this says
    /// how much longer than that the user sat with it (issue #10).
    ///
    /// The shields are brought in line before `then`, so the apps are open by the time the screen
    /// closes; and the page keeps the state it was confirmed on, so what the break does to Sprig
    /// and to the lock does not show on a page that is on its way out.
    public func breakLock(_ then: @escaping () -> Void) {
        let waited = breakTimer.secondsWaited()
        let deps = deps
        held = shown(state)
        Task {
            do {
                _ = try await deps.lock.breakLock()
            } catch {
                held = nil
                return
            }
            deps.analytics.capture(event: AnalyticsEvents.lockBroken, properties: [AnalyticsProperties.secondsWaited: waited])
            await deps.stateChanged()
            then()
        }
    }

    /// The Locked screen is closing. Android throws the screen's saved state away with the
    /// activity; the break's start is kept on disk here, so it is dropped by hand: a break belongs
    /// to the showing it was started on, and no event says the user cancelled it. What is on
    /// screen stays until the screen is gone.
    public func onClosed() { breakTimer.forget() }

    /// Which of its three surfaces the Locked screen shows.
    var surface: LockedSurface {
        LockedSurface.of(breaking: breakTimer.breaking, momentUp: moment, finishing: finishing, open: shown(state).open)
    }
}

/// The three surfaces of the Locked screen, and which one is up. On Android this is the `if` at
/// the heart of `LockActivity`.
enum LockedSurface: Equatable {
    case lock
    case breakPage
    case moment

    /// The break page covers everything while it is open. A day finished here in time plays
    /// "Promise kept" first (`momentUp`), and the moment already stands in while the last tick is
    /// on its way (`finishing`), but only once the screen would otherwise turn gold (`open`).
    static func of(breaking: Bool, momentUp: Bool, finishing: Bool, open: Bool) -> LockedSurface {
        if breaking { return .breakPage }
        return (momentUp || finishing) && open ? .moment : .lock
    }
}

/// The `combine` behind `LockViewModel.state`, kept as a plain function of streams so a test can
/// drive it with a pinned clock. `ticker` is what makes the result live: every emission re-reads
/// `time` for the lock policy, so the window ending lifts the lock on time.
func lockUiFlow(
    lockState: AsyncStream<LockState>,
    sprig: AsyncStream<SprigState>,
    ticker: AsyncStream<Int>,
    time: TimeSource,
    showing: Int = 0
) -> AsyncStream<LockUi> {
    AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
        let task = Task {
            for await (lock, sprigState, _) in combineLatest(lockState, sprig, ticker) {
                let snapshot = lock.snapshot(hardAllowlist: [], launchable: nil)
                let reason = LockPolicy.lockReason(now: time.now(), localTime: time.localTime(), s: snapshot)
                continuation.yield(LockUi(
                    loaded: true, lock: lock, sprig: sprigState,
                    lockActive: reason != nil,
                    blockedStillLocked: LockPolicy.lockScreenShouldStay(pkg: nil, now: time.now(), localTime: time.localTime(), s: snapshot),
                    reason: reason,
                    showing: showing
                ))
            }
            continuation.finish()
        }
        continuation.onTermination = { _ in task.cancel() }
    }
}

/// Where a proof photo ends up. The camera saves it under the app's own folder and hands over its
/// path (`View.photoTick`); the store keeps a file name inside `ProofFiles.directory()`, the folder
/// the app shares with its extensions. So the picture is moved there and its name is what is
/// stored. Where that folder cannot be had (a build without the app group, a Mac) the picture
/// stays where it is and its name is stored all the same.
enum ProofMove {
    static func stored(_ path: String) -> String {
        let taken = URL(fileURLWithPath: path)
        let name = taken.lastPathComponent
        guard let folder = try? ProofFiles.directory() else { return name }
        let kept = folder.appendingPathComponent(name)
        if kept.standardizedFileURL != taken.standardizedFileURL { try? FileManager.default.moveItem(at: taken, to: kept) }
        return name
    }
}
