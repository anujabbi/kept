import Foundation
import KeptCore
import Testing
@testable import KeptData

/// The streams: the current value first, then every change, no value twice in a row, and the
/// clock-driven ones following a clock the test moves.
struct StreamSmokeTests {
    @Test func aStreamGivesTheCurrentValueThenEachChangeAndNoRepeats() async throws {
        let store = try TestStore("2026-11-25", "09:00")
        let prefs = store.graph.prefs
        let settings = Collector(prefs.settings())
        #expect(await settings.wait(count: 1))
        #expect(settings.all == [Settings()])

        // A write that changes nothing the stream reads is not delivered.
        try await prefs.updateSettings { $0 }
        try await prefs.updateSprig { stored in
            var s = stored
            s.level = 9
            return s
        }
        try await prefs.updateSettings { stored in
            var s = stored
            s.dueMinute = 20 * 60
            return s
        }
        #expect(await settings.wait { $0.dueMinute == 20 * 60 } != nil)
        #expect(settings.all == [Settings(), Settings(dueMinute: 20 * 60)])
        #expect(await Collector(prefs.sprigState()).wait { $0.level == 9 } != nil)
    }

    @Test func todayFollowsATickAndANewDay() async throws {
        let store = try TestStore("2026-11-25", "09:00")
        let g = store.graph
        let read = try await g.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
        let today = Collector(g.habits.observeToday())
        let habit = Collector(g.habits.observeHabit(read))
        let record = Collector(g.days.observeToday())
        let dates = Collector(g.time.observeToday())
        #expect(await today.wait { $0.total == 1 && $0.done == 0 } != nil)
        #expect(await record.wait { $0 == nil } != nil)

        _ = try await g.habits.markDone(habitId: read)
        #expect(await today.wait { $0.allDoneOnTime } != nil)
        #expect(await habit.wait { $0?.isDone == true } != nil)
        #expect(await record.wait { $0?.habitsDone == 1 } != nil)

        // Past midnight: the same habit, not done, held to the new day's give-up time.
        store.goTo("2026-11-26", "00:01")
        let tomorrow = try #require(await today.wait { $0.habits.first?.dueMillis == at("2026-11-26", "21:00").toEpochMilli() })
        #expect(tomorrow.done == 0 && tomorrow.total == 1)
        #expect(await habit.wait { $0?.isDone == false && $0?.dueMillis == at("2026-11-26", "21:00").toEpochMilli() } != nil)
        #expect(await record.wait(count: 3))
        #expect(record.all.last == .some(nil))
        #expect(await dates.wait(count: 2))
        #expect(dates.all == [LocalDate(2026, 11, 25), LocalDate(2026, 11, 26)])
    }

    @Test func theLockStateFollowsABreakToItsEnd() async throws {
        let store = try TestStore("2026-11-25", "09:00")
        let g = store.graph
        try await g.prefs.updateSettings { stored in
            var s = stored
            s.onboardingDone = true
            s.breakDurationMin = 15
            return s
        }
        _ = try await g.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
        let goal = try #require(try await g.weeklyGoals.addGoal(title: "Exercise", daysPerWeek: 4))

        let states = Collector(g.lock.observeState())
        let active = Collector(g.lock.observeBreakActive())
        let week = Collector(g.lock.observeBreaksThisWeek())
        let first = try #require(await states.wait { $0.today.total == 1 && $0.weekly.count == 1 })
        #expect(first.breakActiveUntil == nil && first.breaksUsedThisWeek == 0 && !first.unprotectedToday)
        #expect(await active.wait { $0 == nil } != nil)

        let taken = try await g.lock.breakLock()
        let until = Instant.ofEpochMilli(taken.unlockedUntil)
        let onBreak = try #require(await states.wait { $0.breakActiveUntil != nil })
        #expect(onBreak.breakActiveUntil == until && onBreak.breaksUsedThisWeek == 1)
        #expect(await active.wait { $0 == until } != nil)
        #expect(await week.wait { $0.count == 1 } != nil)

        // The state follows a session and a gap as it follows a habit.
        #expect(try await g.weeklyGoals.logToday(goal))
        #expect(await states.wait { $0.weekly.first?.week.doneToday == true } != nil)
        try await g.lock.recordProtectionGap(startMillis: 0, endMillis: 1, reason: "A lock permission was off")
        #expect(await states.wait { $0.unprotectedToday } != nil)

        // Sixteen minutes on, the break is over: the minute tick says so with nothing written.
        store.clock.advance(byMillis: Millis.ofMinutes(16))
        #expect(await states.wait { $0.breakActiveUntil == nil && $0.breaksUsedThisWeek == 1 } != nil)
        #expect(await active.wait(count: 3))
        #expect(active.all == [nil, until, nil])

        // Eight days on, the break has left the rolling week.
        store.clock.advance(byMillis: Millis.ofDays(8))
        #expect(await week.wait { $0.isEmpty } != nil)
        #expect(await states.wait { $0.breaksUsedThisWeek == 0 } != nil)
    }

    @Test func aTestClockWakesItsTimersWhenItMoves() async throws {
        let clock = TestClock(at("2026-11-25", "23:59"), zone: .gmt)
        let ticks = Collector(clock.time.ticker(60_000))
        let dates = Collector(clock.time.observeToday())
        #expect(await ticks.wait(count: 1))
        #expect(await dates.wait(count: 1))
        clock.advance(byMillis: 30_000)  // not a minute yet, and still the 25th
        clock.advance(byMillis: 30_000)
        #expect(await ticks.wait(count: 2))
        #expect(ticks.all == [at("2026-11-25", "23:59").toEpochMilli(), at("2026-11-26", "00:00").toEpochMilli()])
        #expect(await dates.wait(count: 2))
        // The same instant read in Los Angeles is still the 25th.
        clock.zone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        #expect(await dates.wait(count: 3))
        #expect(dates.all == [LocalDate(2026, 11, 25), LocalDate(2026, 11, 26), LocalDate(2026, 11, 25)])
        #expect(clock.time.todayKey() == "2026-11-25" && clock.time.minuteOfDay() == 16 * 60)
        #expect(clock.time.instantAt(date: LocalDate(2026, 11, 25), minuteOfDay: 16 * 60) == clock.now)
    }

    /// The app's streams follow a write made through another connection to the same file once that
    /// connection announces it, as the monitor extension does from its own process.
    @Test func theAppSeesWhatAnExtensionWrote() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kept-data-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent(KeptDatabase.fileName)
        let app = KeptGraph(database: try .open(at: url, role: .app), time: .fixed(at("2026-11-25", "09:00"), zone: .gmt))
        let monitor = KeptGraph(database: try .open(at: url, role: .appExtension), time: .fixed(at("2026-11-25", "09:00"), zone: .gmt))

        let sprig = Collector(app.sprig.state())
        let habits = Collector(app.habits.observeHabits())
        #expect(await sprig.wait { $0 == SprigState() } != nil)
        #expect(await habits.wait { $0.isEmpty } != nil)

        try await monitor.prefs.updateSprig { stored in
            var s = stored
            s.streakDays = 3
            return s
        }
        #expect(await sprig.wait { $0.streakDays == 3 } != nil)
        _ = try await monitor.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
        #expect(await habits.wait { $0.map(\.title) == ["Read"] } != nil)

        // Suspended, a write fails instead of taking the file lock; reads go on. Resumed, it works again.
        app.database.suspend()
        await #expect(throws: (any Error).self) {
            try await app.prefs.updateSprig { $0 }
        }
        #expect(try await app.prefs.currentSprig().streakDays == 3)
        app.database.resume()
        try await app.prefs.updateSprig { stored in
            var s = stored
            s.streakDays = 4
            return s
        }
        #expect(await sprig.wait { $0.streakDays == 4 } != nil)
    }
}
