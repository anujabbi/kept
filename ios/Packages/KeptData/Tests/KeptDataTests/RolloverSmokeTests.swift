import Foundation
import KeptCore
import Testing
@testable import KeptData

/// The rollover across a simulated week with a pinned clock. One daily habit, "Read", the 7:00 am
/// to 9:00 pm window. The week is Monday 23 to Sunday 29 November 2026, ISO week `2026-W48`.
struct RolloverSmokeTests {
    private func store(lastRollover: LocalDate, streak: Int, shield: Bool, shieldWeek: String) async throws -> (TestStore, read: Int) {
        let store = try TestStore(lastRollover.plusDays(1).description, "06:00")
        try await store.graph.prefs.updateSettings { stored in
            var s = stored
            s.onboardingDone = true
            s.firstUseDate = LocalDate(2026, 11, 1)
            return s
        }
        try await store.graph.prefs.updateSprig { _ in
            SprigState(level: 3, streakDays: streak, bestStreak: streak, shieldAvailable: shield, shieldWeekKey: shieldWeek, lastRolloverDate: lastRollover)
        }
        let read = try await store.graph.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
        return (store, read)
    }

    /// "kept", "shield", "hollow" or "missed", with the weekly columns: what the day's row came to.
    private func day(_ store: TestStore, _ day: String) async throws -> String {
        let r = try #require(try await store.graph.database.dayRecordDao().get(day))
        #expect(r.finalized)
        let what = r.countedForStreak ? "kept" : r.shieldConsumed ? "shield" : r.unprotected && !r.writtenOff ? "hollow" : "missed"
        return "\(what) \(r.weeklyDone)/\(r.weeklyDue)" + (r.weeklyMissed.isEmpty ? "" : " \(r.weeklyMissed.replacingOccurrences(of: "\n", with: "+"))")
    }

    @Test func aWeekDayByDayThenACatchUp() async throws {
        let (store, read) = try await store(lastRollover: LocalDate(2026, 11, 22), streak: 6, shield: false, shieldWeek: "2026-W47")
        let g = store.graph
        func tick(_ day: String, _ hhmm: String = "09:00") async throws {
            store.goTo(day, hhmm)
            _ = try #require(try await g.actions.complete(habitId: read))
        }
        func roll(_ day: String, _ hhmm: String = "00:05") async throws -> [RolloverEngine.Output] {
            store.goTo(day, hhmm)
            return try await g.rollover.runPending()
        }

        // Monday: done in time. The new ISO week refills the shield, and day 7 unlocks Bloom.
        try await tick("2026-11-23")
        let monday = try await roll("2026-11-24")
        #expect(monday.count == 1)
        #expect(monday[0].unlocks == [RolloverEngine.Unlock(form: .bloom, date: LocalDate(2026, 11, 23), streakAtUnlock: 7)])
        #expect(try await day(store, "2026-11-23") == "kept 0/0")
        #expect(try await g.database.dayRecordDao().get("2026-11-23") == DayRecordEntity(
            date: "2026-11-23", habitsDone: 1, habitsTotal: 1, countedForStreak: true, levelEnd: 4, formId: SprigForm.bloom.id, streakEnd: 7, finalized: true
        ))
        let unseen = try #require(await Collector(g.sprig.unseenUnlocks()).wait { !$0.isEmpty })
        #expect(unseen.map(\.form) == [.bloom] && unseen[0].streakAtUnlock == 7)
        // Today has a live row from the same run.
        #expect(try await g.database.dayRecordDao().get("2026-11-24") == DayRecordEntity(date: "2026-11-24", habitsDone: 0, habitsTotal: 1))

        // Tuesday: nothing done. The shield takes it.
        _ = try await roll("2026-11-25")
        #expect(try await day(store, "2026-11-24") == "shield 0/0")
        #expect(try await !g.sprig.current().shieldAvailable)

        // Wednesday: ticked at 9:30 pm, after the give-up time. Shown as done, counts for nothing.
        try await tick("2026-11-25", "21:30")
        let wednesday = try await roll("2026-11-26")
        #expect(try await day(store, "2026-11-25") == "missed 0/0")
        #expect(wednesday[0].summary.streakReset && wednesday[0].summary.habitsDone == 1)
        #expect(try await g.sprig.current().streakDays == 0)

        // Thursday: done, with one break and a gap in protection: hollow, it costs and counts nothing.
        store.goTo("2026-11-26", "08:00")
        #expect(try await !g.lock.breakLock().overCap)
        try await g.lock.recordProtectionGap(startMillis: store.clock.now.toEpochMilli(), endMillis: store.clock.now.toEpochMilli() + 60_000, reason: "A lock permission was off")
        try await tick("2026-11-26")
        let thursday = try await roll("2026-11-27")
        #expect(try await day(store, "2026-11-26") == "hollow 0/0")
        #expect(thursday[0].summary.hollow && thursday[0].summary.broken && thursday[0].summary.breaksUsed == 1)
        #expect(try await g.sprig.current().wilted)

        // Friday: done, with a break. A break alone does not write the day off, and a kept day heals the wilt.
        store.goTo("2026-11-27", "08:00")
        _ = try await g.lock.breakLock()
        try await tick("2026-11-27")
        _ = try await roll("2026-11-28")
        #expect(try await day(store, "2026-11-27") == "kept 0/0")
        #expect(try await g.sprig.current() == SprigState(
            level: 4, streakDays: 1, bestStreak: 7, shieldAvailable: false, shieldWeekKey: "2026-W48", lastRolloverDate: LocalDate(2026, 11, 27),
            wilted: false, levelGrantedDate: "2026-11-27"
        ))

        // Saturday: the week's third break and a fourth, over the cap, then done. Sunday: done.
        // No rollover runs until Monday morning.
        store.goTo("2026-11-28", "08:00")
        #expect(try await !g.lock.breakLock().overCap)
        store.goTo("2026-11-28", "08:30")
        #expect(try await g.lock.breakLock().overCap)
        try await tick("2026-11-28")
        try await tick("2026-11-29")
        let recapsBefore = store.recaps.summaries.count
        let catchUp = try await roll("2026-11-30")
        #expect(catchUp.map(\.summary.date) == [LocalDate(2026, 11, 28), LocalDate(2026, 11, 29)])
        #expect(try await day(store, "2026-11-28") == "missed 0/0")
        #expect(catchUp[0].summary.writtenOff && catchUp[0].summary.streakReset && catchUp[0].summary.breaksUsed == 2)
        #expect(try await day(store, "2026-11-29") == "kept 0/0")

        // One recap for the run, about the day the streak was lost, not the last one.
        #expect(store.recaps.summaries.count == recapsBefore + 1)
        #expect(store.recaps.summaries.map(\.date) == (23...28).map { LocalDate(2026, 11, $0) })
        #expect(try await g.prefs.currentSettings().pendingRecapDate == "2026-11-28")
        #expect(try await g.prefs.claimPendingRecap() == "2026-11-28")

        // One `rollover` per day closed; the form changes are reported as they happen.
        #expect(store.analytics.properties(of: "rollover").map { $0["kept"] } == [true, false, false, false, true, false, true].map { .bool($0) })
        #expect(store.analytics.properties(of: "rollover").map { $0["protected"] } == [true, true, true, false, true, true, true].map { .bool($0) })
        #expect(store.analytics.properties(of: "rollover").first == ["kept": .bool(true), "protected": .bool(true), "streak": .int(7), "form": .string("bloom")])
        #expect(store.analytics.properties(of: "form_evolved") == [
            ["from": .string("bud"), "to": .string("bloom")],
            ["from": .string("bloom"), "to": .string("sprig")],
        ])

        // Running it again changes nothing.
        let history = try await g.database.dayRecordDao().between(from: "2026-11-01", to: "2026-12-31")
        let sprig = try await g.sprig.current()
        #expect(sprig == SprigState(
            level: 4, streakDays: 1, bestStreak: 7, shieldAvailable: false, shieldWeekKey: "2026-W48", lastRolloverDate: LocalDate(2026, 11, 29),
            wilted: false, levelGrantedDate: "2026-11-29"
        ))
        #expect(try await g.rollover.runPending().isEmpty)
        #expect(try await roll("2026-11-30", "18:00").isEmpty)
        #expect(try await g.database.dayRecordDao().between(from: "2026-11-01", to: "2026-12-31") == history)
        #expect(try await g.sprig.current() == sprig)
        #expect(store.recaps.summaries.count == recapsBefore + 1)
        #expect(store.analytics.properties(of: "rollover").count == 7)
        #expect(try await g.prefs.currentSettings().pendingRecapDate == nil)
        #expect(history.map(\.date) == (23...30).map { "2026-11-\($0)" })
        #expect(history.last == DayRecordEntity(date: "2026-11-30", habitsDone: 0, habitsTotal: 1))
    }

    @Test func aDayIsJudgedByTheGiveUpTimeInEffectAtRollover() async throws {
        let (store, read) = try await store(lastRollover: LocalDate(2026, 11, 24), streak: 5, shield: false, shieldWeek: "2026-W48")
        let g = store.graph
        func setDue(_ minute: Int) async throws {
            try await g.prefs.updateSettings { stored in
                var s = stored
                s.dueMinute = minute
                return s
            }
        }
        // Wednesday, ticked at 9:30 pm, late for 9:00 pm. The give-up time then moves to 10:00 pm.
        store.goTo("2026-11-25", "21:30")
        let late = try #require(try await g.actions.complete(habitId: read))
        #expect(!late.beforeDue)
        try await setDue(22 * 60)
        store.goTo("2026-11-26", "00:05")
        _ = try await g.rollover.runPending()
        #expect(try await day(store, "2026-11-25") == "kept 0/0")

        // Thursday, ticked at 8:30 pm, in time for 10:00 pm. The give-up time then moves to 8:00 pm.
        store.goTo("2026-11-26", "20:30")
        let inTime = try #require(try await g.actions.complete(habitId: read))
        #expect(inTime.beforeDue)
        try await setDue(20 * 60)
        store.goTo("2026-11-27", "00:05")
        let out = try await g.rollover.runPending()
        #expect(try await day(store, "2026-11-26") == "missed 0/0")
        #expect(out[0].summary.streakReset)
    }

    @Test func aCatchUpOverFourDaysAndASundayJudgesEachDayInItsOwnWeek() async throws {
        // 2 a week, nothing logged by Thursday. Thursday is closed; then no rollover runs until Tuesday.
        let (store, read) = try await store(lastRollover: LocalDate(2026, 11, 26), streak: 5, shield: false, shieldWeek: "2026-W48")
        let g = store.graph
        let goal = try await g.database.weeklyGoalDao().insert(
            WeeklyGoalEntity(title: "Exercise", iconKey: "run", daysPerWeek: 2, createdAt: 0, effectiveFrom: "2026-11-01")
        )
        func readOn(_ day: String) async throws {
            store.goTo(day, "09:00")
            #expect(try await g.habits.markDone(habitId: read) != nil)
        }
        func session(_ day: String) async throws {
            store.goTo(day, "10:00")
            #expect(try await g.weeklyGoals.logToday(goal))
        }
        // Friday: 2 days left, 2 needed. Habit and session done.
        try await readOn("2026-11-27")
        try await session("2026-11-27")
        // Saturday: 1 day left, 1 needed. The habit is done, the session is not.
        try await readOn("2026-11-28")
        // Sunday: a new week, 7 days for 2. Habit done, no session, nothing due.
        try await readOn("2026-11-29")
        // Monday: a session, though none was due.
        try await readOn("2026-11-30")
        try await session("2026-11-30")

        store.goTo("2026-12-01", "08:00")
        let out = try await g.rollover.runPending()

        #expect(out.count == 4)
        #expect(try await day(store, "2026-11-27") == "kept 1/1")
        #expect(try await day(store, "2026-11-28") == "missed 0/1 Exercise")
        #expect(try await day(store, "2026-11-29") == "kept 0/0")
        #expect(try await day(store, "2026-11-30") == "kept 0/0")
        #expect(out.map(\.summary.streakEnd) == [6, 0, 1, 2])
        #expect(store.analytics.properties(of: "rollover").map { $0["kept"] } == [true, false, true, true].map { .bool($0) })
        #expect(store.recaps.summaries.map(\.date) == [LocalDate(2026, 11, 28)])
        #expect(store.recaps.summaries.first?.weeklyMissed == ["Exercise"])
    }

    @Test func nothingRollsBeforeOnboardingIsDoneOrWhenNotAsked() async throws {
        let store = try TestStore("2026-11-25", "00:05")
        let g = store.graph
        #expect(try await g.rollover.runPending().isEmpty)
        #expect(try await g.database.dayRecordDao().get("2026-11-25") == nil)

        // Onboarding finished today: nothing is pending yet, and today gets its row.
        _ = try await g.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
        try await g.prefs.updateSettings { stored in
            var s = stored
            s.onboardingDone = true
            s.firstUseDate = LocalDate(2026, 11, 25)
            return s
        }
        #expect(try await g.rollover.runPending().isEmpty)
        #expect(try await g.database.dayRecordDao().get("2026-11-25") == DayRecordEntity(date: "2026-11-25", habitsTotal: 1))

        // The first day closes the next morning; `notify` off shows nothing and leaves nothing pending.
        store.goTo("2026-11-26", "00:05")
        let out = try await g.rollover.runPending(false)
        #expect(out.map(\.summary.date) == [LocalDate(2026, 11, 25)])
        #expect(store.recaps.summaries.isEmpty)
        #expect(try await g.prefs.currentSettings().pendingRecapDate == nil)
    }

    /// The app and the monitor extension each open the file and each have a runner. Here both are
    /// in one process, which is as close as a unit test gets: two connections, two runners.
    @Test func twoRunnersOnOneFileCloseEachDayOnce() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kept-data-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent(KeptDatabase.fileName)
        let clock = TestClock(at("2026-11-23", "09:00"))
        let appRecaps = RecapRecorder(), extensionRecaps = RecapRecorder()
        let app = KeptGraph(database: try .open(at: url, role: .app), time: clock.time, recap: appRecaps)
        let monitor = KeptGraph(database: try .open(at: url, role: .appExtension), time: clock.time, recap: extensionRecaps)

        try await app.prefs.updateSettings { stored in
            var s = stored
            s.onboardingDone = true
            s.firstUseDate = LocalDate(2026, 11, 1)
            return s
        }
        try await app.prefs.updateSprig { _ in
            SprigState(level: 3, streakDays: 6, bestStreak: 6, shieldAvailable: true, shieldWeekKey: "2026-W48", lastRolloverDate: LocalDate(2026, 11, 22))
        }
        let read = try await app.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
        _ = try await app.actions.complete(habitId: read)
        clock.now = at("2026-11-24", "09:00")
        _ = try await monitor.actions.complete(habitId: read)  // a tick from the other process

        clock.now = at("2026-11-25", "00:00")
        async let fromApp = app.rollover.runPending()
        async let fromMonitor = monitor.rollover.runPending()
        let outputs = try await [fromApp, fromMonitor]

        #expect(outputs.map(\.count).sorted() == [0, 2])
        #expect(appRecaps.summaries.count + extensionRecaps.summaries.count == 1)
        #expect(try await app.sprig.current().streakDays == 8)
        // Bloom at day 7 was unlocked once, not once per runner.
        let gallery = try #require(await Collector(app.sprig.gallery()).wait { _ in true })
        #expect(gallery.map(\.form) == [.bloom])
        #expect(try await monitor.database.dayRecordDao().get("2026-11-24")?.countedForStreak == true)
    }
}
