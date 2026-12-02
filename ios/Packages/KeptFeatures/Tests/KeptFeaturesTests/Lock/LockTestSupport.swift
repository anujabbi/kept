import Foundation
import KeptAnalytics
import KeptCore
import KeptData
import os
import Testing
@testable import KeptFeatures

/// The clock a break countdown reads, moved by the test: milliseconds since the phone started
/// (`now`), the phone's date and time (`wall`), and the waits between the countdown's steps. It
/// stands in for the coroutine test scheduler the Android tests use.
@MainActor
final class TestBreakClock {
    private struct Sleeper {
        var id: Int
        var deadline: Int
        var continuation: CheckedContinuation<Void, Never>
    }

    private(set) var now: Int
    var wall: Int
    private var sleepers: [Sleeper] = []
    private var nextId = 0

    init(now: Int = 5_000_000, wall: Int = 1_795_000_000_000) {
        self.now = now
        self.wall = wall
    }

    /// A timer on this clock.
    func timer(_ saved: any BreakTimerStore, total: Int = breakCountdownSeconds) -> BreakTimer {
        BreakTimer(saved: saved, elapsedMs: { self.now }, wallMs: { self.wall }, sleep: { try await self.sleep($0) }, total: total)
    }

    func sleep(_ millis: Int) async throws {
        nextId += 1
        let id = nextId
        let deadline = now + millis
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if Task.isCancelled {
                    continuation.resume()
                } else {
                    sleepers.append(Sleeper(id: id, deadline: deadline, continuation: continuation))
                }
            }
        } onCancel: {
            Task { @MainActor in self.wake { $0.id == id } }
        }
        try Task.checkCancellation()
    }

    private func wake(_ which: (Sleeper) -> Bool) {
        let due = sleepers.filter(which)
        sleepers.removeAll(where: which)
        for sleeper in due { sleeper.continuation.resume() }
    }

    /// Lets everything that is ready to run on the main actor run, until it waits again.
    func settle() async {
        for _ in 0..<25 { await Task.yield() }
    }

    /// Moves both clocks on by `millis`, running each wait that ends on the way at its own time,
    /// as `advanceTimeBy` followed by `runCurrent` does on Android.
    func advance(_ millis: Int) async {
        await settle()
        let target = now + millis
        while let next = sleepers.map(\.deadline).min(), next <= target {
            wall += max(next - now, 0)
            now = max(now, next)
            wake { $0.deadline <= self.now }
            await settle()
        }
        wall += target - now
        now = target
        await settle()
    }

    /// The phone restarts: the clock that counts from its start begins again at `uptime`, and
    /// `away` milliseconds have really passed. `wallShift` is how far the date and time were
    /// changed by hand on top of that.
    func restart(uptime: Int, away: Int, wallShift: Int = 0) {
        now = uptime
        wall += away + wallShift
        wake { _ in true }
    }
}

/// Records what is reported, as the Android tests' `Recorder` does.
final class LockRecorder: Analytics {
    struct Event: Sendable {
        var name: String
        var properties: [String: AnalyticsScalar]
    }

    private let stored = OSAllocatedUnfairLock<[Event]>(initialState: [])

    var enabled: Bool { true }
    var events: [Event] { stored.withLock { $0 } }

    func capture(event: String, properties: [String: any AnalyticsValue]) {
        stored.withLock { $0.append(Event(name: event, properties: properties.mapValues(\.analyticsScalar))) }
    }

    func screen(name: String, properties: [String: any AnalyticsValue]) {
        stored.withLock { $0.append(Event(name: "screen:\(name)", properties: properties.mapValues(\.analyticsScalar))) }
    }

    func register(key: String, value: any AnalyticsValue) {}
    func restore(_ enabled: Bool) {}
    func setEnabled(_ enabled: Bool) {}

    func count(_ event: String) -> Int { events.filter { $0.name == event }.count }
}

/// Waits until `condition` holds, looking every few milliseconds, for work that lands from
/// another task. Fails the test with `what` when it never does.
///
/// It gives up after a number of looks, not after a time. Every suite that draws shares the main
/// actor with these tests and can hold it for seconds at a stretch; on a slow machine (CI's is
/// about three times slower) a clock runs out while this test is only waiting its turn.
@MainActor
func lockAwait(_ what: String, looks: Int = 20_000, _ condition: @MainActor () async throws -> Bool) async throws {
    for _ in 0..<looks {
        if try await condition() { return }
        try await Task.sleep(for: .milliseconds(3))
    }
    Issue.record("timed out waiting for \(what)")
}

/// The newest value of a stream, for a test that moves a clock and looks at what came out.
@MainActor
final class LockWatch<T: Sendable> {
    private(set) var latest: T?
    private(set) var count = 0
    private var task: Task<Void, Never>?

    init(_ stream: AsyncStream<T>) {
        task = Task { [weak self] in
            for await value in stream {
                guard let self else { return }
                self.latest = value
                self.count += 1
            }
        }
    }

    deinit { task?.cancel() }

    /// The first value that arrives from now on.
    func next() async throws -> T {
        let seen = count
        try await lockAwait("the next value") { self.count > seen }
        return try #require(latest)
    }

    /// The first value for which `condition` holds, now or later.
    func first(_ what: String, where condition: @escaping (T) -> Bool) async throws -> T {
        try await lockAwait(what) { self.latest.map(condition) ?? false }
        return try #require(latest)
    }
}

/// A stream that holds one value, like Kotlin's `flowOf(x)` inside a `combine`.
func lockOne<T: Sendable>(_ value: T) -> AsyncStream<T> {
    AsyncStream { continuation in
        continuation.yield(value)
    }
}

/// "2026-11-21T23:30:00Z" as an instant.
func lockInstant(_ iso: String) -> Instant {
    guard let date = ISO8601DateFormatter().date(from: iso) else { fatalError("not an instant: \(iso)") }
    return Instant(date)
}

/// Reports to a `LockRecorder` what the data layer reports (`habit_completed`, `day_completed`).
struct LockDataRecorder: DataAnalytics {
    let recorder: LockRecorder

    func capture(event: String, properties: [String: DataAnalyticsValue]) {
        recorder.capture(event: event, properties: [:])
    }
}

/// An empty in-memory store on `clock`, reporting to `recorder`, with nothing else behind it.
func lockDependencies(_ clock: TestClock, _ recorder: LockRecorder = LockRecorder()) throws -> Dependencies {
    Dependencies(
        graph: KeptGraph(database: try .inMemory(), time: clock.time, analytics: LockDataRecorder(recorder: recorder)),
        analytics: recorder
    )
}
