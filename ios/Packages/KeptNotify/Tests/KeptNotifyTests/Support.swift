import Foundation
import KeptAnalytics
import KeptCore
import KeptData
import os
import Testing
@testable import KeptNotify

/// A local date and time as an instant: `at("2026-11-25", "09:00")`.
func at(_ day: String, _ hhmm: String, zone: TimeZone = .gmt) -> Instant {
    wall(day, hhmm).toInstant(zone: zone)
}

/// A date and time on the wall clock: `wall("2026-11-25", "09:00")`.
func wall(_ day: String, _ hhmm: String) -> LocalDateTime {
    let time = hhmm.split(separator: ":").compactMap { Int($0) }
    guard let date = LocalDate.parse(day), time.count == 2 else { fatalError("bad date or time: \(day) \(hhmm)") }
    return date.atTime(time[0], time[1])
}

extension Collection {
    /// Kotlin's `single()`: the only element. Fails the test when there is not exactly one.
    func single(sourceLocation: SourceLocation = #_sourceLocation) throws -> Element {
        try #require(count == 1, "expected exactly one element, got \(count)", sourceLocation: sourceLocation)
        return self[startIndex]
    }
}

/// What happened, in order, across the seams a test watches.
final class EventLog: Sendable {
    private let entries = OSAllocatedUnfairLock<[String]>(initialState: [])

    func add(_ entry: String) { entries.withLock { $0.append(entry) } }
    var all: [String] { entries.withLock { $0 } }
}

/// The events the app's analytics were handed, in order.
final class AnalyticsRecorder: Analytics {
    struct Event: Equatable {
        var name: String
        var properties: [String: AnalyticsScalar]
    }

    private let captured = OSAllocatedUnfairLock<[Event]>(initialState: [])
    private let log: EventLog?

    init(log: EventLog? = nil) {
        self.log = log
    }

    var enabled: Bool { true }

    func capture(event: String, properties: [String: any AnalyticsValue]) {
        let scalars = properties.mapValues(\.analyticsScalar)
        captured.withLock { $0.append(Event(name: event, properties: scalars)) }
        log?.add(event)
    }

    func screen(name: String, properties: [String: any AnalyticsValue]) {}
    func register(key: String, value: any AnalyticsValue) {}
    func restore(_ enabled: Bool) {}
    func setEnabled(_ enabled: Bool) {}

    var events: [Event] { captured.withLock { $0 } }
    func named(_ name: String) -> [Event] { events.filter { $0.name == name } }
}

/// The events the data layer reported, in order.
final class DataAnalyticsRecorder: DataAnalytics {
    private let captured = OSAllocatedUnfairLock<[(String, [String: DataAnalyticsValue])]>(initialState: [])

    func capture(event: String, properties: [String: DataAnalyticsValue]) {
        captured.withLock { $0.append((event, properties)) }
    }

    func properties(of event: String) -> [[String: DataAnalyticsValue]] {
        captured.withLock { $0.filter { $0.0 == event }.map(\.1) }
    }
}

/// Stands where the lock package's enforcer stands. Each refresh is written down with what was
/// waiting with the system at that moment, so a test can tell what came before it and what after.
final class LockRecorder: LockEnforcing {
    private let log: EventLog
    private let center: RecordingNotificationCenter
    private let seen = OSAllocatedUnfairLock<[[NotificationRequest]]>(initialState: [])

    init(log: EventLog, center: RecordingNotificationCenter) {
        self.log = log
        self.center = center
    }

    func refresh() async {
        seen.withLock { $0.append(center.pending) }
        log.add("lock.refresh")
    }

    /// What was waiting at each refresh.
    var waitingAtRefresh: [[NotificationRequest]] { seen.withLock { $0 } }
}

/// A day-completion reactor that does the real thing and then fails, as a seam after the tick can.
struct FailingAfter: DayCompletionReactor {
    struct Failed: Error {}

    let inner: any DayCompletionReactor

    func onDayCompleted() async throws {
        try await inner.onDayCompleted()
        throw Failed()
    }

    func onHabitsDoneDayOpen() async throws {
        try await inner.onHabitsDoneDayOpen()
        throw Failed()
    }
}

/// The notification layer over an in-memory store, wired as the app wires it, with a clock the
/// test moves and a notification centre it can read. Wednesday 25 November 2026 unless told
/// otherwise; the store's default window is 7:00 am to 9:00 pm.
struct Rig {
    let clock: TestClock
    let center: RecordingNotificationCenter
    let notifications: KeptNotifications
    let foreground = AppForeground()
    let log = EventLog()
    let analytics: AnalyticsRecorder
    let dataAnalytics = DataAnalyticsRecorder()
    let ledger = MemoryReminderLedger()
    let graph: KeptGraph
    let poster: ReminderPoster
    let scheduler: ReminderScheduler
    let mustDo: MustDoNotifier
    let lock: LockRecorder
    let receiver: NotificationActionReceiver

    /// - Parameters:
    ///   - mustDoRidesAlong: the scheduler also runs the must-do check, as the app's does.
    ///   - failAfterTick: the day-completion seam throws once it has done its work.
    init(
        _ hhmm: String,
        day: String = "2026-11-25",
        zone: TimeZone = .gmt,
        onboarded: Bool = true,
        streak: Int = 5,
        mustDoRidesAlong: Bool = false,
        failAfterTick: Bool = false
    ) async throws {
        let clock = TestClock(at(day, hhmm, zone: zone), zone: zone)
        self.clock = clock
        center = RecordingNotificationCenter(now: { clock.now }, zone: { clock.zone })
        notifications = KeptNotifications(center: center)
        analytics = AnalyticsRecorder(log: log)
        let database = try KeptDatabase.inMemory()
        let dayCompletion = NotificationDayCompletion(notifications: notifications, foreground: foreground, database: database, time: clock.time)
        graph = KeptGraph(
            database: database, time: clock.time, analytics: dataAnalytics,
            dayCompletion: failAfterTick ? FailingAfter(inner: dayCompletion) : dayCompletion, recap: notifications
        )
        poster = ReminderPoster(habits: graph.habits, prefs: graph.prefs, notifications: notifications, time: graph.time)
        mustDo = MustDoNotifier(prefs: graph.prefs, notifications: notifications)
        scheduler = ReminderScheduler(
            habits: graph.habits, prefs: graph.prefs, notifications: notifications, time: graph.time,
            analytics: analytics, ledger: ledger,
            mustDo: mustDoRidesAlong ? mustDo : nil, lock: mustDoRidesAlong ? graph.lock : nil
        )
        lock = LockRecorder(log: log, center: center)
        receiver = NotificationActionReceiver(
            actions: graph.actions, poster: poster, analytics: analytics, habits: graph.habits, lock: lock, reminders: scheduler
        )
        try await graph.prefs.updateSettings { stored in
            var s = stored
            s.onboardingDone = onboarded
            return s
        }
        try await graph.prefs.updateSprig { _ in SprigState(level: 3, streakDays: streak) }
    }

    @discardableResult
    func habit(_ title: String, proof: ProofType = .manual) async throws -> Int {
        try await graph.habits.addHabit(title: title, iconKey: "book", proofType: proof, targetValue: 1, unit: "")
    }

    /// "Exercise, 4 days a week", set on 1 November: with nothing logged since Sunday, Wednesday
    /// 25 November is a must-do day.
    @discardableResult
    func weeklyGoal(_ title: String = "Exercise", days: Int = 4) async throws -> Int {
        try await graph.database.weeklyGoalDao().insert(
            WeeklyGoalEntity(title: title, iconKey: "run", daysPerWeek: days, createdAt: 0, effectiveFrom: "2026-11-01")
        )
    }

    func settings(_ change: @escaping @Sendable (inout Settings) -> Void) async throws {
        try await graph.prefs.updateSettings { stored in
            var s = stored
            change(&s)
            return s
        }
    }

    /// Moves the clock, and shows whatever was waiting for a time that has now come.
    func goTo(_ day: String, _ hhmm: String) {
        clock.now = at(day, hhmm, zone: clock.zone)
        center.deliverDue()
    }

    /// The same, later on 25 November.
    func goTo(_ hhmm: String) {
        goTo("2026-11-25", hhmm)
    }

    // MARK: - What is waiting and showing

    /// The rungs waiting, as "kind date HH:mm", earliest first.
    var waiting: [String] {
        center.pending.map { request in
            let id = request.identifier.dropFirst(KeptNotifications.idReminder.count + 1)
            let parts = id.split(separator: ".")
            guard let at = request.fireAt else { return String(id) }
            return "\(parts[0]) \(at.date) \(clockTime(at.time))"
        }
    }

    func pending(_ kind: ReminderKind, _ day: String = "2026-11-25") throws -> NotificationRequest {
        try center.pending.filter { $0.identifier == "kept.reminder.\(kind.eventValue).\(day)" }.single()
    }

    /// The titles of the buttons a request carries.
    func buttons(_ request: NotificationRequest) -> [String] {
        center.registered.first { $0.identifier == request.categoryIdentifier }?.actions.map(\.title) ?? []
    }

    var showing: [NotificationRequest] { center.delivered.map(\.request) }
    var remindersShowing: [NotificationRequest] { showing.filter { KeptNotifications.isReminder($0.identifier) } }

    /// The person uses a button of a notification that is showing; iOS takes the notification
    /// down as it hands the button over.
    @discardableResult
    func press(_ button: String, on request: NotificationRequest) async -> NotificationRoute? {
        center.dismiss([request.identifier])
        return await receiver.onReceive(NotificationResponse(action: .button(button), request: request))
    }
}

func clockTime(_ time: LocalTime) -> String {
    String(format: "%02d:%02d", time.hour, time.minute)
}
