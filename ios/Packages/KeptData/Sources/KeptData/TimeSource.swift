// Port of core/data/TimeSource.kt.

import Foundation
import KeptCore
import os

/// Single source of "now" so tests can pin the clock.
///
/// Built from a `now` closure and a time zone, where Android injects a `java.time.Clock`.
public struct TimeSource: Sendable {
    private let clock: @Sendable () -> Instant
    private let zoneId: @Sendable () -> TimeZone
    /// Waits `millis`, counted from the clock reading `since` (epoch millis). Real time ignores
    /// `since`; a `TestClock` uses it so a move made just before the wait began still ends it.
    private let sleep: @Sendable (_ millis: Int, _ since: Int) async throws -> Void

    public init(now: @escaping @Sendable () -> Instant, zone: TimeZone) {
        self.init(now: now, zone: { zone })
    }

    /// `zone` is asked every time, for a clock whose zone can move (the phone travelling, or a test).
    public init(now: @escaping @Sendable () -> Instant, zone: @escaping @Sendable () -> TimeZone) {
        self.init(now: now, zone: zone, sleep: { millis, _ in try await Task.sleep(for: .milliseconds(millis)) })
    }

    init(
        now: @escaping @Sendable () -> Instant,
        zone: @escaping @Sendable () -> TimeZone,
        sleep: @escaping @Sendable (_ millis: Int, _ since: Int) async throws -> Void
    ) {
        clock = now
        zoneId = zone
        self.sleep = sleep
    }

    /// The device's clock in the device's zone, following a zone change while the app runs.
    public static let system = TimeSource(now: { Instant(Date()) }, zone: { TimeZone.autoupdatingCurrent })

    /// A clock that never moves.
    public static func fixed(_ instant: Instant, zone: TimeZone) -> TimeSource {
        TimeSource(now: { instant }, zone: zone)
    }

    public func now() -> Instant { clock() }
    public func nowMillis() -> Int { clock().toEpochMilli() }
    public func zone() -> TimeZone { zoneId() }
    public func today() -> LocalDate { localDateTime().toLocalDate() }
    public func todayKey() -> String { today().description }
    public func localTime() -> LocalTime { localDateTime().toLocalTime() }
    public func localDateTime() -> LocalDateTime { clock().toLocalDateTime(zone: zoneId()) }
    public func minuteOfDay() -> Int {
        let t = localTime()
        return t.hour * 60 + t.minute
    }

    public func instantAt(date: LocalDate, minuteOfDay: Int) -> Instant {
        date.atTime(minuteOfDay / 60, minuteOfDay % 60).toInstant(zone: zoneId())
    }

    /// Emits the local date now and again whenever it changes (checked every 20 s).
    public func observeToday() -> AsyncStream<LocalDate> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task {
                var last: LocalDate?
                while !Task.isCancelled {
                    let now = clock()
                    let date = now.toLocalDate(zone: zoneId())
                    if date != last {
                        last = date
                        continuation.yield(date)
                    }
                    do { try await sleep(20_000, now.toEpochMilli()) } catch { break }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Emits every `periodMillis`; used for live timers. A reader that falls behind gets the
    /// latest tick, not a backlog.
    public func ticker(_ periodMillis: Int = 1_000) -> AsyncStream<Int> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task {
                while !Task.isCancelled {
                    let now = nowMillis()
                    continuation.yield(now)
                    do { try await sleep(periodMillis, now) } catch { break }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// A clock a test pins and moves: the instant, and the zone the phone is in. Not in the Android
/// source, where each test writes its own `java.time.Clock`.
///
/// Time only passes when the test says so. Moving it wakes whatever `time.observeToday()` and
/// `time.ticker()` were waiting for once their wait is over on this clock, so a test that steps
/// past midnight sees the new day without waiting in real time.
public final class TestClock: Sendable {
    private struct Sleeper {
        var deadline: Int
        var continuation: CheckedContinuation<Void, Never>
    }

    private struct State {
        var now: Instant
        var zone: TimeZone
        var sleepers: [Int: Sleeper] = [:]
        var nextSleeper = 0
    }

    private let state: OSAllocatedUnfairLock<State>

    public init(_ now: Instant, zone: TimeZone = .gmt) {
        state = OSAllocatedUnfairLock(initialState: State(now: now, zone: zone))
    }

    public var now: Instant {
        get { state.withLock { $0.now } }
        set { wake(after: { $0.now = newValue }, everyone: false) }
    }

    /// A new zone can change the date with no time passing, so it wakes every waiter to look again.
    public var zone: TimeZone {
        get { state.withLock { $0.zone } }
        set { wake(after: { $0.zone = newValue }, everyone: true) }
    }

    public func advance(byMillis millis: Int) {
        wake(after: { $0.now = $0.now.plusMillis(millis) }, everyone: false)
    }

    /// The `TimeSource` that reads this clock.
    public var time: TimeSource {
        TimeSource(now: { self.now }, zone: { self.zone }, sleep: { millis, since in try await self.sleep(until: since + millis) })
    }

    private func wake(after change: @Sendable (inout State) -> Void, everyone: Bool) {
        let due = state.withLock { state -> [CheckedContinuation<Void, Never>] in
            change(&state)
            let nowMillis = state.now.toEpochMilli()
            let ready = state.sleepers.filter { everyone || $0.value.deadline <= nowMillis }
            for id in ready.keys { state.sleepers[id] = nil }
            return ready.values.map(\.continuation)
        }
        for continuation in due { continuation.resume() }
    }

    /// Waits until this clock reads `deadline` (epoch millis) or later, or the task is cancelled.
    private func sleep(until deadline: Int) async throws {
        let id = state.withLock { state -> Int in
            state.nextSleeper += 1
            return state.nextSleeper
        }
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                let resumeNow = state.withLock { state -> Bool in
                    if Task.isCancelled || state.now.toEpochMilli() >= deadline { return true }
                    state.sleepers[id] = Sleeper(deadline: deadline, continuation: continuation)
                    return false
                }
                if resumeNow { continuation.resume() }
            }
        } onCancel: {
            let waiting = state.withLock { $0.sleepers.removeValue(forKey: id)?.continuation }
            waiting?.resume()
        }
        try Task.checkCancellation()
    }
}
