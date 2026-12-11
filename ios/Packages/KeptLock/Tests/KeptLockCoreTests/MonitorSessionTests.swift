import Foundation
import KeptCore
import KeptData
@testable import KeptLockCore
import os
import Testing

/// What the monitor extension does on a wake-up, over a store in a file as the extension has it.
struct MonitorSessionTests {
    /// The recaps the rollover handed over.
    final class Recaps: RecapNotifier {
        private let dates = OSAllocatedUnfairLock<[LocalDate]>(initialState: [])
        func showRecap(summary: RolloverEngine.DaySummary, unlocks: [RolloverEngine.Unlock]) async { dates.withLock { $0.append(summary.date) } }
        var shown: [LocalDate] { dates.withLock { $0 } }
    }

    private let url = temporaryDirectory().appendingPathComponent("kept.db")
    private let system = FakeScreenTime()
    private let surface = ShieldSurface(directory: temporaryDirectory())
    private let recaps = Recaps()
    private let mustDo = Recorder<Int>()
    /// This install's container, where its mark is kept (`RestoreGate`).
    private let marks = temporaryDirectory()

    /// A store the app wrote on Wednesday morning: onboarding done on Tuesday, one habit, not ticked.
    private func seed() async throws {
        let app = KeptGraph(database: try .open(at: url, role: .app), time: .fixed(at(9, 0), zone: .gmt))
        try await app.prefs.updateSettings { stored in
            var settings = stored
            settings.onboardingDone = true
            settings.firstUseDate = wednesday.minusDays(1)
            return settings
        }
        _ = try await app.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
    }

    private func session(at now: Instant) -> MonitorSession {
        let url = url
        let mustDo = mustDo
        return MonitorSession(
            system: system,
            recapNotifier: recaps,
            postMustDoNotices: { graph in mustDo.add((try? await graph.habits.today().total) ?? -1) },
            surface: surface,
            time: .fixed(now, zone: .gmt),
            openDatabase: { try .open(at: url, role: .appExtension) },
            markDirectory: marks
        )
    }

    /// The seeded store as a backup brings it back: marked by the install that made it, on an
    /// install that has left no mark of its own.
    private func seedRestored() async throws {
        try await seed()
        let app = KeptGraph(database: try .open(at: url, role: .app), time: .fixed(at(9, 0), zone: .gmt))
        await RestoreGate(directory: temporaryDirectory(), prefs: app.prefs).adoptIfUnmarked()
    }

    /// Nothing runs behind the restore question (#319): Android's boot receiver holding back.
    @Test func aWakeUpWhileTheRestoreQuestionIsOpenDoesNothing() async throws {
        try await seedRestored()
        await session(at: at(7, 0)).wake(activity: LockActivityNames.daily, started: true)
        await session(at: at(0, 0, on: wednesday.plusDays(1))).wake(activity: LockActivityNames.rollover, started: true)
        #expect(!system.shielded, "nothing is locked on the strength of data the person has not chosen to keep")
        #expect(system.snapshot.clearCalls == 0)
        #expect(recaps.shown.isEmpty, "no day is closed")
        #expect(mustDo.all.isEmpty, "no notice is posted")
        let app = KeptGraph(database: try .open(at: url, role: .app), time: .fixed(at(9, 0), zone: .gmt))
        #expect(try await app.prefs.currentSprig().lastRolloverDate == nil)
    }

    @Test func onceTheRestoreQuestionIsSettledAWakeUpLocksAsBefore() async throws {
        try await seedRestored()
        let app = KeptGraph(database: try .open(at: url, role: .app), time: .fixed(at(9, 0), zone: .gmt))
        // "Restore what I had", as the app settles it.
        await RestoreGate(directory: marks, prefs: app.prefs).clear()
        await session(at: at(7, 0)).wake(activity: LockActivityNames.daily, started: true)
        #expect(system.shielded)
        #expect(mustDo.all == [1])
    }

    /// A store no marking build has opened is never held back: an update is not a restore.
    @Test func aStoreFromBeforeTheMarkIsNotHeldBack() async throws {
        try await seed()
        await session(at: at(7, 0)).wake(activity: LockActivityNames.daily, started: true)
        #expect(system.shielded)
    }

    @Test func aWakeUpInsideTheWindowPutsTheShieldUpWithTheAppClosed() async throws {
        try await seed()
        await session(at: at(7, 0)).wake(activity: LockActivityNames.daily, started: true)
        #expect(system.shielded)
        #expect(surface.readFace() == .habits)
        #expect(system.snapshot.started.isEmpty, "the monitor registers no schedule: that is the app's job, and here it could loop")
        #expect(mustDo.all == [1], "the must-do notices are asked for once, with the store open")
    }

    @Test func theWakeUpAtTheGiveUpTimeTakesTheShieldDown() async throws {
        try await seed()
        await session(at: at(20, 59)).wake(activity: LockActivityNames.daily, started: true)
        #expect(system.shielded)
        await session(at: at(21, 0)).wake(activity: LockActivityNames.daily, started: false)
        #expect(!system.shielded)
    }

    @Test func theMidnightWakeUpClosesYesterdayAndHandsOverTheRecap() async throws {
        try await seed()
        let thursday = wednesday.plusDays(1)
        await session(at: at(0, 0, on: thursday)).wake(activity: LockActivityNames.rollover, started: true)
        #expect(recaps.shown == [wednesday], "Tuesday, the first day, and Wednesday are closed; the recap is the last day's")
        let reopened = KeptGraph(database: try .open(at: url, role: .app), time: .fixed(at(0, 1, on: thursday), zone: .gmt))
        #expect(try await reopened.sprig.current().lastRolloverDate == wednesday)
        #expect(try await reopened.days.get(wednesday)?.finalized == true)
        #expect(try await reopened.prefs.currentSettings().pendingRecapDate == wednesday.description)
        #expect(!system.shielded, "midnight is outside the 7:00 am to 9:00 pm window")
    }

    @Test func aMidnightThatWasMissedIsCaughtUpByTheNextWakeUp() async throws {
        try await seed()
        let thursday = wednesday.plusDays(1)
        // The phone was off at midnight; the daily schedule's start at 7:00 is the first wake-up.
        await session(at: at(7, 0, on: thursday)).wake(activity: LockActivityNames.daily, started: true)
        #expect(recaps.shown == [wednesday])
        #expect(system.shielded, "Thursday's habit is not ticked yet")
        // And a second wake-up the same day closes nothing again.
        await session(at: at(21, 0, on: thursday)).wake(activity: LockActivityNames.daily, started: false)
        #expect(recaps.shown == [wednesday])
    }

    /// A session on a clock that only moves when the session waits.
    private func session(on clock: TestClock, pauses: Recorder<Int>) -> MonitorSession {
        let url = url
        return MonitorSession(
            system: system, recapNotifier: recaps, postMustDoNotices: { _ in }, onGapRecorded: { _ in }, surface: surface, time: clock.time,
            openDatabase: { try .open(at: url, role: .appExtension) }, markDirectory: marks,
            pause: { millis in
                pauses.add(millis)
                clock.advance(byMillis: millis)
            }
        )
    }

    @Test func aWakeUpAMomentBeforeTheLockStartWaitsForIt() async throws {
        try await seed()
        let clock = TestClock(at(6, 59).plusSeconds(59).plusMillis(200))
        let pauses = Recorder<Int>()
        await session(on: clock, pauses: pauses).wake(activity: LockActivityNames.daily, started: true)
        #expect(pauses.all == [850], "the 800 milliseconds to 7:00, and a little")
        #expect(system.shielded, "without the wait the lock would not start until something else woke the monitor")
    }

    @Test func aWakeUpAMomentBeforeMidnightStillClosesTheDay() async throws {
        try await seed()
        let clock = TestClock(at(23, 59).plusSeconds(59).plusMillis(500))
        let pauses = Recorder<Int>()
        await session(on: clock, pauses: pauses).wake(activity: LockActivityNames.rollover, started: true)
        #expect(pauses.all.count == 1)
        // Before midnight only Tuesday, the first day, can be closed; Wednesday is closed after the wait.
        #expect(recaps.shown == [wednesday.minusDays(1), wednesday])
    }

    @Test func aWakeUpAMomentBeforeTheBreakEndsBringsTheLockBack() async throws {
        try await seed()
        let app = KeptGraph(database: try .open(at: url, role: .app), time: .fixed(at(9, 0).plusMillis(700), zone: .gmt))
        _ = try await app.lock.breakLock()
        // What the app registered when the break was taken.
        let registered = LockSchedules.of(settings: try await app.prefs.currentSettings(), breakActiveUntil: at(9, 30).plusMillis(700), now: at(9, 1), zone: .gmt)
        for schedule in registered { try system.startMonitoring(schedule) }
        // The break ends at 9:30:00.7; the wake-up comes at 9:30:00.1.
        let clock = TestClock(at(9, 30).plusMillis(100))
        let pauses = Recorder<Int>()
        await session(on: clock, pauses: pauses).wake(activity: LockActivityNames.breakEnd, started: false)
        #expect(pauses.all == [650])
        #expect(system.shielded)
        #expect(system.monitoredNames == [LockActivityNames.daily, LockActivityNames.rollover], "the finished break's schedule is stopped, the others are left")
        #expect(system.snapshot.started.count == registered.count, "and nothing is registered by the monitor")
    }

    @Test func aWakeUpOnTimeDoesNotWait() async throws {
        try await seed()
        let pauses = Recorder<Int>()
        await session(on: TestClock(at(7, 0)), pauses: pauses).wake(activity: LockActivityNames.daily, started: true)
        await session(on: TestClock(at(20, 59).plusSeconds(57)), pauses: pauses).wake(activity: LockActivityNames.daily, started: false)
        #expect(pauses.all.isEmpty, "three seconds early is not a wake-up for that edge")
        #expect(system.shielded)
    }

    @Test func aStoreThatCannotBeOpenedLeavesTheShieldAsItWas() async throws {
        struct Locked: Error {}
        system.shieldEverything(except: nil)
        let session = MonitorSession(system: system, postMustDoNotices: { [mustDo] _ in mustDo.add(0) }, surface: surface, openDatabase: { throw Locked() }, markDirectory: marks)
        await session.wake(activity: LockActivityNames.night, started: false)
        #expect(system.shielded, "before the first unlock after a restart the store cannot be read; nothing is cleared on that")
        #expect(system.snapshot.clearCalls == 0)
        #expect(mustDo.all.isEmpty)
    }

    @Test func theStoreIsLetGoWhenTheWakeUpIsOver() async throws {
        try await seed()
        weak var held: KeptDatabase?
        let url = url
        let opened = OSAllocatedUnfairLock<KeptDatabase?>(initialState: nil)
        let session = MonitorSession(system: system, surface: surface, time: .fixed(at(9, 0), zone: .gmt), openDatabase: {
            let database = try KeptDatabase.open(at: url, role: .appExtension)
            opened.withLock { $0 = database }
            return database
        }, markDirectory: marks)
        await session.wake(activity: LockActivityNames.daily, started: true)
        held = opened.withLock { database in
            defer { database = nil }
            return database
        }
        #expect(held == nil, "nothing keeps the store open between wake-ups")
    }

    /// The extension's callbacks are synchronous: the work is done when the call returns.
    @Test func aSynchronousCallbackWaitsForTheWork() async throws {
        try await seed()
        let session = session(at: at(9, 0))
        let system = system
        let finished = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            // A thread of its own, as the system's callback has: not one of the concurrency pool's.
            Thread.detachNewThread {
                let finished = session.wakeAndWait(activity: LockActivityNames.daily, started: true)
                continuation.resume(returning: finished && system.shielded)
            }
        }
        #expect(finished)
    }

    @Test func blockingGivesUpAfterItsTimeout() async {
        let gaveUp = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            Thread.detachNewThread {
                let finished = Blocking.run(timeout: 0.05) { try? await Task.sleep(for: .seconds(2)) }
                continuation.resume(returning: !finished)
            }
        }
        #expect(gaveUp)
    }
}
