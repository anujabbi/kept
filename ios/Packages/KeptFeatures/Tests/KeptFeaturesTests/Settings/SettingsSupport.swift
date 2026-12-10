import Foundation
import KeptAccount
import KeptAnalytics
import KeptCore
import KeptData
import os
import SwiftUI
import Testing
@testable import KeptFeatures
import KeptUI

/// The events a view model reported, in order.
final class SettingsAnalyticsRecorder: Analytics {
    private let captured = OSAllocatedUnfairLock<[(String, [String: AnalyticsScalar])]>(initialState: [])

    let enabled = true

    func capture(event: String, properties: [String: any AnalyticsValue]) {
        captured.withLock { $0.append((event, properties.mapValues(\.analyticsScalar))) }
    }

    func screen(name: String, properties: [String: any AnalyticsValue]) {}
    func register(key: String, value: any AnalyticsValue) {}
    func restore(_ enabled: Bool) {}
    func setEnabled(_ enabled: Bool) {}

    var events: [String] { captured.withLock { $0.map(\.0) } }

    /// The `setting` of every `settings_changed_during_lock`, in order.
    var lockEvents: [AnalyticsScalar?] {
        captured.withLock { $0.filter { $0.0 == AnalyticsEvents.settingsChangedDuringLock }.map { $0.1[AnalyticsProperties.setting] } }
    }

    func properties(of event: String) -> [[String: AnalyticsScalar]] {
        captured.withLock { $0.filter { $0.0 == event }.map(\.1) }
    }
}

/// An account layer a test steers: who is signed in, and how the next sign-in and delete end.
final class SettingsFakeAccounts: AccountRepository {
    private struct State {
        var account: AccountState
        var followers: [UUID: AsyncStream<AccountState>.Continuation] = [:]
        var signIn: SignInResult = .success
        var delete: DeleteResult = .success
        var calls: [String] = []
    }

    private let state: OSAllocatedUnfairLock<State>
    /// While closed, a sign-in, sign-out or delete waits here, so a test can look at "busy".
    private let gate = OSAllocatedUnfairLock<(open: Bool, waiting: [CheckedContinuation<Void, Never>])>(initialState: (true, []))

    init(_ account: AccountState = .signedOut) {
        state = OSAllocatedUnfairLock(initialState: State(account: account))
    }

    var current: AccountState { state.withLock { $0.account } }
    var calls: [String] { state.withLock { $0.calls } }

    func set(_ account: AccountState) {
        state.withLock { state in
            guard state.account != account else { return }
            state.account = account
            for follower in state.followers.values { follower.yield(account) }
        }
    }

    func nextSignIn(_ result: SignInResult) { state.withLock { $0.signIn = result } }
    func nextDelete(_ result: DeleteResult) { state.withLock { $0.delete = result } }

    func hold() { gate.withLock { $0.open = false } }

    func release() {
        let waiting = gate.withLock { gate -> [CheckedContinuation<Void, Never>] in
            gate.open = true
            defer { gate.waiting = [] }
            return gate.waiting
        }
        for continuation in waiting { continuation.resume() }
    }

    private func pass() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let open = gate.withLock { gate -> Bool in
                if !gate.open { gate.waiting.append(continuation) }
                return gate.open
            }
            if open { continuation.resume() }
        }
    }

    func account() -> AsyncStream<AccountState> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(of: AccountState.self, bufferingPolicy: .bufferingNewest(1))
        continuation.onTermination = { [state] _ in state.withLock { _ = $0.followers.removeValue(forKey: id) } }
        state.withLock { state in
            state.followers[id] = continuation
            continuation.yield(state.account)
        }
        return stream
    }

    private func signIn(_ how: String, as who: AccountState) async -> SignInResult {
        state.withLock { $0.calls.append(how) }
        await pass()
        let result = state.withLock { $0.signIn }
        if result == .success { set(who) }
        return result
    }

    func signInWithGoogle() async -> SignInResult {
        await signIn("google", as: .signedIn(email: "sam.rivera@gmail.com", displayName: "Sam Rivera"))
    }

    func signInWithApple() async -> SignInResult {
        await signIn("apple", as: .signedIn(email: "sam@privaterelay.appleid.com", displayName: "Sam Rivera"))
    }

    func signOut() async {
        state.withLock { $0.calls.append("signOut") }
        await pass()
        set(.signedOut)
    }

    func deleteAccount() async -> DeleteResult {
        state.withLock { $0.calls.append("delete") }
        await pass()
        let result = state.withLock { $0.delete }
        if result == .success { set(.signedOut) }
        return result
    }

    func clearOnPhone() async {
        state.withLock { $0.calls.append("clearOnPhone") }
        set(.signedOut)
    }
}

/// Permissions a test grants and takes away, counting what was asked.
final class SettingsFakePermissions: PermissionsSource {
    private let state: OSAllocatedUnfairLock<(granted: Set<PermissionKind>, grantsOnRequest: Bool, requests: [PermissionKind])>

    init(granted: Set<PermissionKind> = [], grantsOnRequest: Bool = true) {
        state = OSAllocatedUnfairLock(initialState: (granted, grantsOnRequest, []))
    }

    var requests: [PermissionKind] { state.withLock { $0.requests } }

    func set(_ kind: PermissionKind, _ granted: Bool) {
        state.withLock { if granted { $0.granted.insert(kind) } else { $0.granted.remove(kind) } }
    }

    func granted(_ kind: PermissionKind) async -> Bool { state.withLock { $0.granted.contains(kind) } }

    func request(_ kind: PermissionKind) async -> Bool {
        state.withLock { state in
            state.requests.append(kind)
            if state.grantsOnRequest { state.granted.insert(kind) }
            return state.granted.contains(kind)
        }
    }
}

/// Counts the calls that stand in for Android's service start and worker scheduling.
final class SettingsSeams: LockEnforcing, ReminderScheduling {
    private let counts = OSAllocatedUnfairLock(initialState: (refreshed: 0, rescheduled: 0, cleared: 0))

    func refresh() async { counts.withLock { $0.refreshed += 1 } }
    func rescheduleAll() async { counts.withLock { $0.rescheduled += 1 } }
    func clear() async { counts.withLock { $0.cleared += 1 } }

    var refreshed: Int { counts.withLock { $0.refreshed } }
    var rescheduled: Int { counts.withLock { $0.rescheduled } }
    var cleared: Int { counts.withLock { $0.cleared } }
}

/// Everything a Settings test stands on: an in-memory store, a clock the test moves, recording
/// seams, and the view models over them, kept running the way a screen's `.task` keeps them.
@MainActor
final class SettingsWorld {
    let clock: TestClock
    let analytics = SettingsAnalyticsRecorder()
    let accounts: SettingsFakeAccounts
    let permissions = SettingsFakePermissions()
    let seams = SettingsSeams()
    let deps: Dependencies
    private var running: [Task<Void, Never>] = []

    /// `day` and `hhmm` are the local date and time, in GMT: `SettingsWorld("2026-11-25", "09:00")`.
    init(_ day: String, _ hhmm: String, account: AccountState = .signedOut) throws {
        clock = TestClock(Self.at(day, hhmm))
        accounts = SettingsFakeAccounts(account)
        deps = Dependencies(
            graph: KeptGraph(database: try .inMemory(), time: clock.time), analytics: analytics, accounts: accounts,
            permissions: permissions, lockControl: seams, reminders: seams
        )
    }

    deinit { for task in running { task.cancel() } }

    static func at(_ day: String, _ hhmm: String) -> Instant {
        let time = hhmm.split(separator: ":").compactMap { Int($0) }
        guard let date = LocalDate.parse(day), time.count == 2 else { fatalError("bad date or time: \(day) \(hhmm)") }
        return date.atTime(time[0], time[1]).toInstant(zone: .gmt)
    }

    func goTo(_ day: String, _ hhmm: String) {
        clock.now = Self.at(day, hhmm)
    }

    var database: KeptDatabase { deps.graph.database }

    /// A Settings view model, following the stores.
    func settings() -> SettingsViewModel {
        let vm = SettingsViewModel(deps: deps)
        running.append(Task { await vm.run() })
        return vm
    }

    /// A weekly goals view model, following the stores.
    func goals() -> WeeklyGoalsViewModel {
        let vm = WeeklyGoalsViewModel(deps: deps)
        running.append(Task { await vm.run() })
        return vm
    }

    /// Waits until `done`, as the Android tests' `await` does. It gives up after 4,000 looks rather
    /// than after a time: the render tests hold the main actor for seconds at a stretch, and a
    /// clock would run out while this test was only waiting its turn.
    func await(_ what: String, sourceLocation: SourceLocation = #_sourceLocation, _ done: () async throws -> Bool) async rethrows {
        for _ in 0..<4_000 {
            if try await done() { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
        Issue.record("timed out waiting for \(what)", sourceLocation: sourceLocation)
    }

    // What is stored.

    func habits() async throws -> [HabitEntity] { try await database.habitDao().active() }
    func habitTitles() async throws -> [String] { try await habits().map(\.title) }
    func activeGoals() async throws -> [WeeklyGoalEntity] { try await database.weeklyGoalDao().active() }
    func goalTitles() async throws -> [String] { try await activeGoals().map(\.title) }

    /// Whether an app with no exception would be locked right now.
    func locked() async throws -> Bool {
        let state = try await deps.lock.currentState()
        return LockPolicy.isLockActive(now: deps.time.now(), localTime: deps.time.localTime(), s: state.snapshot(hardAllowlist: [], launchable: nil))
    }
}

/// A no-break space as an ordinary one, as the Android tests read text.
func plain(_ text: String) -> String { text.replacingOccurrences(of: "\u{00A0}", with: " ") }

/// The promise page as a test drives it: the page's model, wired to its callers the way
/// `PromisePage` wires it. Done hands the promise over; once saved, Sprig cheers and the page
/// closes by itself, which here happens at once instead of after `promiseCheerMs`.
@MainActor
final class PromiseDriver {
    let model: PromisePageModel
    let limits: PromiseLimits
    private let onDone: (PromiseDraft, @escaping () -> Void) -> Void
    private let onClose: () -> Void
    private let remove: PromiseRemove?
    private let taken: Set<String>

    init(
        initial: PromiseDraft, limits: PromiseLimits = PromiseLimits(), taken: Set<String> = [], remove: PromiseRemove? = nil,
        onDone: @escaping (PromiseDraft, @escaping () -> Void) -> Void, onClose: @escaping () -> Void = {}
    ) {
        model = PromisePageModel(initial: initial, limits: limits)
        self.limits = limits
        self.taken = taken
        self.remove = remove
        self.onDone = onDone
        self.onClose = onClose
    }

    /// The sentence as it reads on screen.
    var sentence: String { plain(model.draft.sentence) }

    var canDone: Bool { model.canDone(taken: taken) }

    func open(_ blank: PromiseBlank) { model.onOpen(blank) }

    /// The labels of `blank`'s list, top to bottom.
    func labels(_ blank: PromiseBlank) -> [String] { model.options(blank, limits: limits).map { plain($0.label) } }

    func option(_ blank: PromiseBlank, _ tag: String) -> PromiseOption? {
        model.options(blank, limits: limits).first { $0.tag == "promise_option_\(tag)" }
    }

    /// A tap on the blank, then on the option with the Android test tag `promise_option_<tag>`.
    func pick(_ blank: PromiseBlank, _ tag: String, sourceLocation: SourceLocation = #_sourceLocation) {
        if model.open != blank { model.onOpen(blank) }
        guard let option = option(blank, tag) else {
            Issue.record("no option \(tag) in the \(blank) list", sourceLocation: sourceLocation)
            return
        }
        model.onPick(blank, option)
    }

    func pickDays(_ n: Int) { pick(.days, "days_\(n)") }

    /// A tap on Done. If the save goes through, the cheer runs its course and the page closes.
    func done() {
        model.done(taken: taken) { draft, saved in
            self.onDone(draft) {
                saved()
                self.model.close(self.onClose)
            }
        }
    }

    /// A tap on Done that stops where Sprig starts cheering.
    func doneWithoutClosing() {
        model.done(taken: taken, onDone: onDone)
    }

    /// A tap on Cancel.
    func cancel() { model.cancel(onClose) }

    /// The cheer has run its `promiseCheerMs`: the page closes by itself.
    func cheerEnds() { model.close(onClose) }

    func tapRemove() {
        if let remove, remove.allowed { model.remove(remove) }
    }
}

/// How big a view draws itself with nothing to hold it to a size (or at `width`), in points: what
/// the Android tests read off a node to check a touch target is at least 48 by 48.
@MainActor
func settingsDrawnSize(_ view: some View, width: Double? = nil, fontScale: Double = 1) -> CGSize {
    let renderer = ImageRenderer(
        content: KeptTheme(reduceMotion: true) { view.frame(width: width.map { CGFloat($0) }) }
            .environment(\.keptFontScale, fontScale)
            .environment(\.keptStaticRender, true)
    )
    renderer.scale = 1
    guard let image = renderer.cgImage else { return .zero }
    return CGSize(width: image.width, height: image.height)
}
