import Foundation
import KeptCore
import Testing
@testable import KeptData

/// One path through each repository on an in-memory store, starting from the debug seed.
/// Wednesday 25 November 2026, 9:00 am, inside the default 7:00 am to 9:00 pm lock window.
struct RepositorySmokeTests {
    @Test func theSeedGivesEveryScreenSomethingToShow() async throws {
        let store = try TestStore("2026-11-25", "09:00")
        let g = store.graph
        try await g.seeder.seedIfNeeded()
        try await g.seeder.seedIfNeeded()  // seeded once

        let settings = try await g.prefs.currentSettings()
        #expect(settings.seeded && settings.onboardingDone)
        #expect(settings.firstUseDate == LocalDate(2026, 11, 12))

        let today = try await g.habits.today()
        #expect(today.habits.map(\.habit.title) == ["Exercise", "Read"])
        #expect(today.habits.map(\.subtitle) == ["30 min", "10 pages"])
        #expect(today.done == 0 && today.total == 2 && !today.allDone)
        #expect(today.habits[0].dueMillis == at("2026-11-25", "21:00").toEpochMilli())

        // 13 past days, day 5 a shielded miss: the streak is 12, and Bud and Bloom are unlocked.
        let sprig = try await g.sprig.current()
        #expect(sprig == SprigState(level: 13, streakDays: 12, bestStreak: 12, shieldAvailable: true, shieldWeekKey: "2026-W48", lastRolloverDate: LocalDate(2026, 11, 24)))
        let gallery = try #require(await Collector(g.sprig.gallery()).wait { _ in true })
        #expect(gallery.map(\.form) == [.bloom, .bud, .sprig])
        #expect(gallery.allSatisfy { $0.seen })
        #expect(try #require(await Collector(g.sprig.unseenUnlocks()).wait { _ in true }).isEmpty)

        let history = try #require(await Collector(g.days.observeHistory()).wait { _ in true })
        #expect(history.count == 13)
        #expect(history.first?.date == "2026-11-24" && history.last?.date == "2026-11-12")
        let shielded = try #require(try await g.days.get(LocalDate(2026, 11, 20)))
        #expect(shielded.shieldConsumed && !shielded.countedForStreak && shielded.habitsDone == 1)

        let lastSeven = try #require(await Collector(g.days.observeLastSeven()).wait { _ in true })
        #expect(lastSeven.map(\.0) == (19...25).map { LocalDate(2026, 11, $0) })
        #expect(lastSeven.last?.1 == DayRecordEntity(date: "2026-11-25", habitsDone: 0, habitsTotal: 2))

        // Nothing is pending, and running the rollover says so.
        #expect(try await g.rollover.runPending().isEmpty)
        #expect(store.recaps.summaries.isEmpty)
    }

    @Test func habitsAndWeeklyGoalsShareOneOrderAndKeepTheirLimits() async throws {
        let store = try TestStore("2026-11-25", "09:00")
        let g = store.graph
        let read = try await g.habits.addHabit(title: "  Read ", iconKey: "book", proofType: .manual, targetValue: 10, unit: "pages")
        let exercise = try #require(try await g.weeklyGoals.addGoal(title: " Exercise ", daysPerWeek: 4, targetValue: 30, unit: "min"))
        let tidy = try await g.habits.addHabit(title: "Tidy room", iconKey: "tidy", proofType: .photo, targetValue: 1, unit: "photo")

        #expect(try await g.habits.today().habits.map(\.habit) == [
            HabitEntity(id: read, title: "Read", iconKey: "book", proofType: .manual, targetValue: 10, unit: "pages", sortOrder: 0, createdAt: store.clock.now.toEpochMilli()),
            HabitEntity(id: tidy, title: "Tidy room", iconKey: "tidy", proofType: .photo, targetValue: 1, unit: "photo", sortOrder: 2, createdAt: store.clock.now.toEpochMilli()),
        ])
        let goal = try #require(try await g.weeklyGoals.thisWeek().first)
        #expect(goal.goal == WeeklyGoalEntity(
            id: exercise, title: "Exercise", iconKey: "run", daysPerWeek: 4, createdAt: store.clock.now.toEpochMilli(),
            effectiveFrom: "2026-11-25", sortOrder: 1, targetValue: 30, unit: "min"
        ))
        // Set on a Wednesday: the first week asks for 3, and the day it was set is not a must-do day.
        #expect(goal.week.target == 3 && !goal.week.isMustDay && goal.loggedTodayAt == nil)

        // Validation is the last guard, and it throws rather than store.
        for (title, days, target, unit) in [("   ", 3, nil, nil), (String(repeating: "x", count: 29), 3, nil, nil), ("Read", 0, nil, nil), ("Read", 8, nil, nil), ("Read", 3, 0, "min"), ("Read", 3, 1000, "min"), ("Read", 3, 30, " "), ("Read", 3, 30, nil), ("Read", 3, nil, "min")] as [(String, Int, Int?, String?)] {
            await #expect(throws: IllegalArgumentError.self) {
                try await g.weeklyGoals.addGoal(title: title, daysPerWeek: days, targetValue: target, unit: unit)
            }
        }
        await #expect(throws: IllegalArgumentError.self) {
            try await g.weeklyGoals.updateGoal(id: exercise, title: "Exercise", daysPerWeek: 4, targetValue: 0, unit: "min")
        }
        await #expect(throws: IllegalArgumentError.self) {
            try await g.weeklyGoals.replaceAll(Array(repeating: WeeklyGoalSpec(title: "Run", daysPerWeek: 2, targetValue: nil, unit: nil), count: 4))
        }

        // Three goals at most; two saves at once at two goals add only one.
        #expect(try await g.weeklyGoals.addGoal(title: "Study", daysPerWeek: 2) != nil)
        async let a = g.weeklyGoals.addGoal(title: "Late 1", daysPerWeek: 3)
        async let b = g.weeklyGoals.addGoal(title: "Late 2", daysPerWeek: 3)
        let saved = try await [a, b]
        #expect(saved.compactMap { $0 }.count == 1)
        #expect(try await g.weeklyGoals.addGoal(title: "One more", daysPerWeek: 3) == nil)
        #expect(try await g.database.weeklyGoalDao().active().count == WeeklyGoalRules.maxGoals)

        // An edit is one statement on an active goal; a removed one is left as it was.
        #expect(try await g.weeklyGoals.updateGoal(id: exercise, title: " Read Dune ", daysPerWeek: 2, targetValue: nil, unit: nil))
        let edited = try #require(try await g.database.weeklyGoalDao().byId(exercise))
        #expect(edited.title == "Read Dune" && edited.iconKey == "book" && edited.daysPerWeek == 2 && edited.targetValue == nil && edited.effectiveFrom == "2026-11-25")
        try await g.weeklyGoals.removeGoal(exercise)
        #expect(try await !g.weeklyGoals.updateGoal(id: exercise, title: "Back", daysPerWeek: 5, targetValue: nil, unit: nil))
        #expect(try await !g.weeklyGoals.logToday(exercise))

        // Onboarding's "Start today": the goals go after the habits, and a retry leaves the same set.
        let specs = [WeeklyGoalSpec(title: "Exercise", daysPerWeek: 4, targetValue: 30, unit: "min"), WeeklyGoalSpec(title: "Practice", daysPerWeek: 2, targetValue: nil, unit: nil)]
        try await g.weeklyGoals.replaceAll(specs)
        try await g.weeklyGoals.replaceAll(specs)
        let replaced = try await g.database.weeklyGoalDao().active()
        #expect(replaced.map(\.title) == ["Exercise", "Practice"])
        #expect(replaced.map(\.sortOrder) == [3, 4])

        // Ten habits at most, held in the write.
        for n in 3...HabitLimits.maxHabits {
            #expect(try await g.habits.addHabitWithinLimit(title: "Habit \(n)", iconKey: "write", proofType: .manual, targetValue: 1, unit: "times") != nil)
        }
        #expect(try await g.habits.addHabitWithinLimit(title: "One more", iconKey: "write", proofType: .manual, targetValue: 1, unit: "times") == nil)
        try await g.habits.removeHabit(tidy)
        #expect(try await g.habits.addHabitWithinLimit(title: "Room again", iconKey: "write", proofType: .manual, targetValue: 1, unit: "times") != nil)
    }

    @Test func oneSessionADayAndUndoRemovesIt() async throws {
        let store = try TestStore("2026-11-25", "12:00")
        let goals = store.graph.weeklyGoals
        store.goTo("2026-11-16", "12:00")  // set the week before, so this week has the full target
        let id = try #require(try await goals.addGoal(title: "Exercise", daysPerWeek: 4))
        store.goTo("2026-11-25", "12:00")

        // Wednesday with nothing logged since Sunday: 4 owed, 4 days left.
        var week = try #require(try await goals.thisWeek().first).week
        #expect(week.isMustDay && week.needed == 4 && week.remaining == 4)
        #expect(try await goals.logToday(id))
        #expect(try await !goals.logToday(id))
        let logged = try #require(try await goals.thisWeek().first)
        #expect(logged.week.done == 1 && logged.week.doneToday && !logged.week.isMustDay && logged.week.todayCounts)
        #expect(logged.loggedTodayAt == store.clock.now.toEpochMilli())
        #expect(try await goals.thisWeek().mustDoLoggedAt() == [store.clock.now.toEpochMilli()])
        #expect(try await goals.undoToday(id))
        #expect(try await !goals.undoToday(id))
        week = try #require(try await goals.thisWeek().first).week
        #expect(week.done == 0 && week.isMustDay)
    }

    @Test func aBreakOpensAppsCostsALevelAndTheFourthInAWeekWritesTheDayOff() async throws {
        let store = try TestStore("2026-11-21", "09:00")
        let g = store.graph
        try await g.prefs.updateSettings { stored in
            var s = stored
            s.onboardingDone = true
            s.breakDurationMin = 15
            return s
        }
        try await g.prefs.updateSprig { stored in
            var s = stored
            s.level = 6
            return s
        }
        let read = try await g.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")

        var state = try await g.lock.currentState()
        #expect(state.habitsIncomplete && state.breaksRemaining == 3 && state.userExceptions.isEmpty)
        #expect(state.isLockActiveNow(now: store.clock.now, localTime: g.time.localTime()))
        #expect(state.isDailyLockActiveNow(now: store.clock.now, localTime: g.time.localTime()))
        #expect(!state.isNightLockActiveNow(now: store.clock.now, localTime: g.time.localTime()))
        #expect(LockPolicy.lockReason(now: store.clock.now, localTime: g.time.localTime(), s: state.snapshot(hardAllowlist: [], launchable: nil)) == .daily)

        // Three breaks on earlier days of the same rolling week, none over the cap.
        for daysAgo in [5, 3, 1] {
            store.clock.now = at("2026-11-21", "09:00").plusMillis(-Millis.ofDays(daysAgo))
            #expect(try await !g.lock.breakLock().overCap)
        }
        store.goTo("2026-11-21", "09:00")
        state = try await g.lock.currentState()
        #expect(state.breaksUsedThisWeek == 3 && state.nextBreakOverCap && state.breakActiveUntil == nil)

        let fourth = try await g.lock.breakLock()
        #expect(fourth.overCap && fourth.date == "2026-11-21" && fourth.levelCost == 1)
        #expect(fourth.unlockedUntil == store.clock.now.toEpochMilli() + 15 * 60_000)
        state = try await g.lock.currentState()
        #expect(state.breakActiveUntil == Instant.ofEpochMilli(fourth.unlockedUntil))
        #expect(!state.isLockActiveNow(now: store.clock.now, localTime: g.time.localTime()))
        let day = try #require(try await g.days.get(LocalDate(2026, 11, 21)))
        #expect(day.breaksUsed == 1 && day.broken && day.writtenOff)
        #expect(try await g.days.get(LocalDate(2026, 11, 20))?.writtenOff == false)
        let sprig = try await g.sprig.current()
        #expect(sprig.level == 2 && sprig.wilted)

        // Ending the break early locks again; so does the break running out.
        try await g.lock.endBreakEarly()
        #expect(try await g.lock.currentState().breakActiveUntil == nil)
        #expect(try await g.lock.currentState().isLockActiveNow(now: store.clock.now, localTime: g.time.localTime()))

        // A gap is recorded against today and marks the day unprotected.
        try await g.lock.recordProtectionGap(startMillis: store.clock.now.toEpochMilli() - 600_000, endMillis: store.clock.now.toEpochMilli(), reason: "A lock permission was off")
        #expect(try await g.days.get(LocalDate(2026, 11, 21))?.unprotected == true)
        #expect(try await g.lock.currentState().unprotectedToday)
        let gaps = try #require(await Collector(g.lock.observeGapsToday()).wait { !$0.isEmpty })
        #expect(gaps.map(\.reason) == ["A lock permission was off"])

        // Every habit done: the daily lock lets go.
        _ = try await g.habits.markDone(habitId: read)
        state = try await g.lock.currentState()
        #expect(state.today.allDone && !state.habitsIncomplete)
        #expect(!state.isLockActiveNow(now: store.clock.now, localTime: g.time.localTime()))

        // Exceptions are one opaque selection and its size, kept with the settings.
        #expect(try await g.prefs.currentSettings().exceptionsSelection == nil)
        try await g.lock.setExceptions(selection: Data([1, 2, 3]), count: 2)
        let exceptions = try #require(await Collector(g.lock.observeExceptions()).wait { $0.count == 2 })
        #expect(exceptions == LockExceptions(selection: Data([1, 2, 3]), count: 2))
        state = try await g.lock.currentState()
        #expect(state.settings.exceptionsSelection == Data([1, 2, 3]) && state.settings.exceptionsCount == 2)
        try await g.lock.setExceptions(selection: nil, count: 0)
        #expect(try await g.prefs.currentSettings().exceptionsSelection == nil)
        #expect(try await g.prefs.currentSettings().exceptionsCount == 0)
    }

    @Test func aPromiseSwitchesBetweenEveryDayAndSomeDaysAWeekAndBack() async throws {
        let store = try TestStore("2026-11-23", "09:00")  // Monday
        let g = store.graph
        let read = try await g.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 10, unit: "pages")
        let exercise = try await g.habits.addHabit(title: "Exercise", iconKey: "run", proofType: .manual, targetValue: 30, unit: "min")
        _ = try await g.habits.markDone(habitId: exercise)
        store.goTo("2026-11-24", "09:00")
        _ = try await g.habits.markDone(habitId: exercise)
        store.goTo("2026-11-25", "09:00")  // Wednesday: Monday and Tuesday done, today not yet

        // 4 days a week from Wednesday with 2 done: 2 owed, 4 days left, so today can be skipped.
        #expect(try await g.promises.toWeeklyOpens(habitId: exercise, days: 4))
        #expect(try await !g.promises.toWeeklyOpens(habitId: 99, days: 4))
        let draft = PromiseRules.ofHabit(title: "Exercise", proof: .manual, target: 30, unit: "min").withDays(4)
        let goalId = try #require(try await g.promises.toWeekly(habitId: exercise, d: draft))
        let goal = try #require(try await g.weeklyGoals.thisWeek().first)
        #expect(goal.id == goalId && goal.goal.sortOrder == 1 && goal.goal.effectiveFrom == "2026-11-23")
        #expect(goal.goal.targetValue == 30 && goal.goal.unit == "min" && goal.goal.iconKey == "run")
        #expect(goal.week.done == 2 && goal.week.target == 4)
        #expect(try await g.habits.today().habits.map(\.id) == [read])
        #expect(try await g.days.get(LocalDate(2026, 11, 25)) == DayRecordEntity(date: "2026-11-25", habitsDone: 0, habitsTotal: 1))
        // The last every-day habit stays every day.
        #expect(try await g.promises.toWeekly(habitId: read, d: PromiseRules.ofHabit(title: "Read", proof: .manual, target: 10, unit: "pages").withDays(3)) == nil)

        // Back to every day, with today's session logged: today is done.
        #expect(try await g.weeklyGoals.logToday(goalId))
        let back = PromiseRules.ofGoal(title: "Exercise", days: 4, target: 30, unit: "min").withDays(nil)
        let habitId = try #require(try await g.promises.toDaily(goalId: goalId, d: back))
        let today = try await g.habits.today()
        #expect(today.habits.map(\.id) == [read, habitId])
        #expect(today.habits[1].isDone && today.habits[1].habit.sortOrder == 1 && today.habits[1].progress == 30)
        #expect(try await g.weeklyGoals.thisWeek().isEmpty)
        #expect(try await g.days.get(LocalDate(2026, 11, 25))?.habitsDone == 1)
    }

    @Test func thePreferencesHandOutARecapOnceAndKeepTodaysMustDoMarks() async throws {
        let store = try TestStore("2026-11-25", "09:00")
        let prefs = store.graph.prefs
        #expect(try await prefs.currentSettings() == Settings())
        #expect(try await prefs.currentSprig() == SprigState())

        try await prefs.updateSettings { stored in
            var s = stored
            s.pendingRecapDate = "2026-11-24"
            s.firstUseDate = LocalDate(2026, 11, 1)
            s.nightLockEnabled = true
            return s
        }
        // Ten claims at once: one gets the date.
        let claims = try await withThrowingTaskGroup(of: String?.self) { group in
            for _ in 0..<10 { group.addTask { try await prefs.claimPendingRecap() } }
            var all: [String?] = []
            for try await claim in group { all.append(claim) }
            return all
        }
        #expect(claims.compactMap { $0 } == ["2026-11-24"])
        var settings = try await prefs.currentSettings()
        #expect(settings.pendingRecapDate == nil && settings.nightLockEnabled && settings.nightFromMinute == 23 * 60)

        // As on Android, a first-use date is never cleared by an update.
        try await prefs.updateSettings { stored in
            var s = stored
            s.firstUseDate = nil
            return s
        }
        settings = try await prefs.currentSettings()
        #expect(settings.firstUseDate == LocalDate(2026, 11, 1))

        try await prefs.markMustDoNotified(goalId: 3, date: "2026-11-24")
        try await prefs.markMustDoNotified(goalId: 12, date: "2026-11-25")
        try await prefs.markMustDoNotified(goalId: 4, date: "2026-11-25")
        #expect(try await prefs.mustDoNotified() == [12: "2026-11-25", 4: "2026-11-25"])

        try await prefs.clearAll()
        #expect(try await prefs.currentSettings() == Settings())
        #expect(try await prefs.mustDoNotified().isEmpty)
    }

    @Test func proofsLiveInOneFolderAndAreStoredByName() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("kept-proof-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try ProofFiles.directory(in: root)
        var isDirectory: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory) && isDirectory.boolValue)
        #expect(folder.lastPathComponent == "proof")
        #expect(ProofFiles.newPath(nowMillis: 1_790_000_000_000) == "proof_1790000000000.jpg")
    }
}
