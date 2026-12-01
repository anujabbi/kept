import Foundation
import GRDB
import KeptCore
import os
import Testing
@testable import KeptData

/// A local date and time as an instant: `at("2026-11-25", "09:00")`.
func at(_ day: String, _ hhmm: String, zone: TimeZone = .gmt) -> Instant {
    let time = hhmm.split(separator: ":").compactMap { Int($0) }
    guard let date = LocalDate.parse(day), time.count == 2 else { fatalError("bad date or time: \(day) \(hhmm)") }
    return date.atTime(time[0], time[1]).toInstant(zone: zone)
}

/// The events the data layer reported, in order.
final class AnalyticsRecorder: DataAnalytics {
    private let captured = OSAllocatedUnfairLock<[(String, [String: DataAnalyticsValue])]>(initialState: [])

    func capture(event: String, properties: [String: DataAnalyticsValue]) {
        captured.withLock { $0.append((event, properties)) }
    }

    var events: [String] { captured.withLock { $0.map(\.0) } }

    func properties(of event: String) -> [[String: DataAnalyticsValue]] {
        captured.withLock { $0.filter { $0.0 == event }.map(\.1) }
    }
}

/// Counts what `HabitActions` raised about the day.
final class DayCompletionCounter: DayCompletionReactor {
    private let counts = OSAllocatedUnfairLock(initialState: (completed: 0, habitsDoneDayOpen: 0))

    func onDayCompleted() async throws { counts.withLock { $0.completed += 1 } }
    func onHabitsDoneDayOpen() async throws { counts.withLock { $0.habitsDoneDayOpen += 1 } }

    var completed: Int { counts.withLock { $0.completed } }
    var habitsDoneDayOpen: Int { counts.withLock { $0.habitsDoneDayOpen } }
}

/// The recaps the rollover asked to show.
final class RecapRecorder: RecapNotifier {
    private let shown = OSAllocatedUnfairLock<[RolloverEngine.DaySummary]>(initialState: [])

    func showRecap(summary: RolloverEngine.DaySummary, unlocks: [RolloverEngine.Unlock]) async {
        shown.withLock { $0.append(summary) }
    }

    var summaries: [RolloverEngine.DaySummary] { shown.withLock { $0 } }
}

/// The whole data layer on an in-memory store, with a clock the test moves and seams that record.
struct TestStore {
    let clock: TestClock
    let analytics = AnalyticsRecorder()
    let dayCompletion = DayCompletionCounter()
    let recaps = RecapRecorder()
    let graph: KeptGraph

    init(_ day: String, _ hhmm: String, zone: TimeZone = .gmt) throws {
        clock = TestClock(at(day, hhmm, zone: zone), zone: zone)
        graph = KeptGraph(database: try .inMemory(), time: clock.time, analytics: analytics, dayCompletion: dayCompletion, recap: recaps)
    }

    func goTo(_ day: String, _ hhmm: String) {
        clock.now = at(day, hhmm, zone: clock.zone)
    }
}

/// Reads a stream in the background so a test can ask what it has delivered so far.
final class Collector<T: Sendable>: Sendable {
    private let values = OSAllocatedUnfairLock<[T]>(initialState: [])
    private let task: Task<Void, Never>

    init(_ stream: AsyncStream<T>) {
        let values = values
        task = Task {
            for await value in stream { values.withLock { $0.append(value) } }
        }
    }

    deinit { task.cancel() }

    var all: [T] { values.withLock { $0 } }

    /// Waits until a delivered value passes `test`, and returns it; nil after `seconds`.
    func wait(seconds: Double = 5, for test: @Sendable (T) -> Bool) async -> T? {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            if let match = values.withLock({ $0.last(where: test) }) { return match }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return nil
    }

    /// Waits until `count` values have been delivered; false after `seconds`.
    func wait(seconds: Double = 5, count: Int) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            if values.withLock({ $0.count }) >= count { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }
}

// MARK: - The few Kotlin calls the ported tests lean on

extension Collection {
    /// Kotlin's `single()`: the only element. Fails the test when there is not exactly one.
    func single(sourceLocation: SourceLocation = #_sourceLocation) throws -> Element {
        try #require(count == 1, "expected exactly one element, got \(count)", sourceLocation: sourceLocation)
        return self[startIndex]
    }
}

extension AsyncStream where Element: Sendable {
    /// Kotlin's `flow.first()`: what the stream holds now.
    func first() async -> Element? {
        for await value in self { return value }
        return nil
    }
}

extension KeptDatabase {
    /// Runs SQL as written, for a row no data access object writes that way.
    func execute(_ sql: String) async throws {
        try await writer.write { try $0.execute(sql: sql) }
    }

    /// Each row of a query as its columns' text, `null` for none, joined with `|`.
    func rows(_ sql: String) async throws -> [String] {
        try await writer.read { db in
            try Row.fetchAll(db, sql: sql).map { row in
                row.map { _, value in value.isNull ? "null" : (String.fromDatabaseValue(value) ?? "\(value)") }.joined(separator: "|")
            }
        }
    }
}
