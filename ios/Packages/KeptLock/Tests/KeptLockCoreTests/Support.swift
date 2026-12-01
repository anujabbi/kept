import Foundation
import KeptCore
import KeptData
import KeptLockCore
import os

/// The week the Android weekly lock tests use: Sunday 22 November 2026.
let sunday = LocalDate.of(2026, 11, 22)
let wednesday = sunday.plusDays(3)
let longAgo = LocalDate.of(2026, 11, 1)

/// A time on `date` as an instant, in GMT unless a zone is given.
func at(_ hour: Int, _ minute: Int, on date: LocalDate = wednesday, zone: TimeZone = .gmt) -> Instant {
    date.atTime(hour, minute).toInstant(zone: zone)
}

/// A weekly goal and its week on `today`, with sessions logged on `done`.
func goal(
    _ title: String = "Exercise",
    daysPerWeek: Int,
    today: LocalDate = wednesday,
    done: Set<LocalDate> = [],
    from: LocalDate = longAgo,
    id: Int = 1
) -> WeeklyGoalWeek {
    WeeklyGoalWeek(
        goal: WeeklyGoalEntity(id: id, title: title, iconKey: "run", daysPerWeek: daysPerWeek, createdAt: 0, effectiveFrom: from.description),
        week: WeeklyGoalRules.week(goal: WeeklyGoalRules.Goal(daysPerWeek: daysPerWeek, effectiveFrom: from), sessionDates: done, today: today)
    )
}

/// A lock state for the planner: `habits` habits of which `done` are ticked, a 7:00 am to 9:00 pm
/// lock window, night lockdown off, onboarding finished, unless said otherwise.
func lockState(
    lockFrom: Int = 7 * 60,
    due: Int = 21 * 60,
    habits: Int = 1,
    done: Int = 0,
    weekly: [WeeklyGoalWeek] = [],
    breakUntil: Instant? = nil,
    night: NightSetting = NightSetting(),
    onboardingDone: Bool = true,
    unprotectedToday: Bool = false,
    exceptions: Data? = nil
) -> LockState {
    let today = (0..<habits).map { index in
        HabitToday(
            habit: HabitEntity(id: index + 1, title: "Habit \(index + 1)", iconKey: "book", proofType: .manual, targetValue: 1, unit: "", createdAt: 0),
            entry: index < done ? HabitEntryEntity(habitId: index + 1, date: wednesday.description, progressValue: 1, completedAt: 1) : nil
        )
    }
    return LockState(
        settings: Settings(
            onboardingDone: onboardingDone, lockFromMinute: lockFrom, dueMinute: due,
            nightLockEnabled: night.enabled, nightFromMinute: night.fromMinute, nightUntilMinute: night.untilMinute,
            exceptionsSelection: exceptions, exceptionsCount: exceptions == nil ? 0 : 1
        ),
        today: TodaySummary(habits: today),
        breakActiveUntil: breakUntil,
        breaksUsedThisWeek: 0,
        userExceptions: [],
        unprotectedToday: unprotectedToday,
        weekly: weekly
    )
}

/// Night lockdown switched on, 11:00 pm to 7:00 am unless said otherwise.
func nightOn(from: Int = 23 * 60, until: Int = 7 * 60) -> NightSetting {
    NightSetting(enabled: true, fromMinute: from, untilMinute: until)
}

func plan(_ state: LockState, _ now: Instant, access: ScreenTimeAccess = .granted, zone: TimeZone = .gmt) -> LockPlan {
    LockPlanner.plan(state: state, now: now, zone: zone, access: access)
}

func time(_ hour: Int, _ minute: Int, _ second: Int = 0) -> LockSchedule.Time {
    LockSchedule.Time(hour: hour, minute: minute, second: second)
}

func daily(_ name: String, _ start: LockSchedule.Time, _ end: LockSchedule.Time) -> LockSchedule {
    LockSchedule(name: name, start: start, end: end, repeats: true)
}

/// Screen Time as the enforcer sees it, kept in memory: what is shielded, what is monitored, and
/// how often each was asked for.
final class FakeScreenTime: ScreenTimeSystem {
    struct State {
        var access = ScreenTimeAccess.granted
        /// Nil while the shield is down; otherwise the exceptions it was put up with.
        var shield: Data??
        var monitored: [String: LockSchedule] = [:]
        var started: [LockSchedule] = []
        var stopped: [String] = []
        var shieldCalls = 0
        var clearCalls = 0
        var startError: (any Error)?
        var inAccess = 0
        var mostInAccess = 0
    }

    struct Refused: Error {}

    private let state = OSAllocatedUnfairLock(initialState: State())

    var access: ScreenTimeAccess {
        get { state.withLock { $0.access } }
        set { state.withLock { $0.access = newValue } }
    }

    /// When set, every `startMonitoring` throws it, as Screen Time does without access.
    var startError: (any Error)? {
        get { state.withLock { $0.startError } }
        set { state.withLock { $0.startError = newValue } }
    }

    var snapshot: State { state.withLock { $0 } }
    var shielded: Bool { snapshot.shield != nil }
    var monitoredNames: [String] { snapshot.monitored.keys.sorted() }

    func access() async -> ScreenTimeAccess {
        state.withLock {
            $0.inAccess += 1
            $0.mostInAccess = max($0.mostInAccess, $0.inAccess)
        }
        // Give another pass every chance to run alongside this one, if passes could overlap.
        for _ in 0..<5 { await Task.yield() }
        return state.withLock {
            $0.inAccess -= 1
            return $0.access
        }
    }

    func shieldEverything(except exceptions: Data?) {
        state.withLock {
            $0.shield = .some(exceptions)
            $0.shieldCalls += 1
        }
    }

    func clearShield() {
        state.withLock {
            $0.shield = nil
            $0.clearCalls += 1
        }
    }

    func monitoredSchedules() -> [LockSchedule] {
        state.withLock { $0.monitored.values.sorted { $0.name < $1.name } }
    }

    func startMonitoring(_ schedule: LockSchedule) throws {
        try state.withLock {
            if let error = $0.startError { throw error }
            $0.monitored[schedule.name] = schedule
            $0.started.append(schedule)
        }
    }

    func stopMonitoring(_ names: [String]) {
        state.withLock {
            for name in names { $0.monitored[name] = nil }
            $0.stopped += names
        }
    }
}

/// The data layer in memory with a clock the test moves, a fake Screen Time, a folder for the
/// shield's files, and the enforcer over them.
struct LockRig {
    let clock: TestClock
    let graph: KeptGraph
    let system = FakeScreenTime()
    let surface: ShieldSurface
    let gaps = Recorder<String>()
    let enforcer: LockEnforcer

    /// Onboarding is finished and one habit, "Read", is left, unless `setUp` says otherwise.
    init(_ now: Instant, zone: TimeZone = .gmt) async throws {
        clock = TestClock(now, zone: zone)
        graph = KeptGraph(database: try .inMemory(), time: clock.time)
        surface = ShieldSurface(directory: temporaryDirectory())
        let gaps = gaps
        enforcer = LockEnforcer(graph: graph, system: system, surface: surface, onGapRecorded: { gaps.add($0) })
        try await graph.prefs.updateSettings { stored in
            var settings = stored
            settings.onboardingDone = true
            return settings
        }
    }

    @discardableResult
    func addHabit(_ title: String = "Read") async throws -> Int {
        try await graph.habits.addHabit(title: title, iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
    }

    func settings(_ change: @escaping @Sendable (inout Settings) -> Void) async throws {
        try await graph.prefs.updateSettings { stored in
            var settings = stored
            change(&settings)
            return settings
        }
    }

    func gapsToday() async throws -> Int {
        try await graph.database.protectionGapDao().countForDate(graph.time.todayKey())
    }
}

/// What a hook was called with, in order.
final class Recorder<T: Sendable>: Sendable {
    private let values = OSAllocatedUnfairLock<[T]>(initialState: [])
    func add(_ value: T) { values.withLock { $0.append(value) } }
    var all: [T] { values.withLock { $0 } }
}

/// A new empty folder under the system's temporary directory.
func temporaryDirectory() -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("kept-lock-tests-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}
