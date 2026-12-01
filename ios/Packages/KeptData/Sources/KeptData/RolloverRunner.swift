// Port of core/data/RolloverRunner.kt.

internal import GRDB
import KeptCore

/// Something that can show the end-of-day recap notification. Implemented in the notification layer.
///
/// `async`, where Android's is a plain call: `runPending` waits for it, so a monitor extension
/// that runs the rollover with the app closed has handed the notification over before it returns.
public protocol RecapNotifier: Sendable {
    func showRecap(summary: RolloverEngine.DaySummary, unlocks: [RolloverEngine.Unlock]) async
}

/// Runs the rollover for every day that has passed since the last one. Safe to call often: it is
/// idempotent and serialized.
///
/// A run is one transaction on the store: it reads the last day closed, closes each day after it
/// and moves the mark, or does none of it. So the app and the monitor extension, each with its
/// own runner in its own process, cannot both close the same day.
public actor RolloverRunner {
    private let sprig: SprigRepository
    private let habits: HabitRepository
    private let time: TimeSource
    private let recap: any RecapNotifier
    private let analytics: any DataAnalytics
    private let database: KeptDatabase
    private let mutex = AsyncMutex()

    public init(
        prefs: KeptPreferences,
        habitDao: HabitDao,
        entryDao: HabitEntryDao,
        dayDao: DayRecordDao,
        breakDao: LockBreakDao,
        gapDao: ProtectionGapDao,
        sprig: SprigRepository,
        habits: HabitRepository,
        time: TimeSource,
        recap: any RecapNotifier,
        analytics: any DataAnalytics,
        weeklyGoalDao: WeeklyGoalDao,
        weeklyEntryDao: WeeklyGoalEntryDao
    ) {
        self.sprig = sprig
        self.habits = habits
        self.time = time
        self.recap = recap
        self.analytics = analytics
        database = .shared(
            prefs.database, habitDao.database, entryDao.database, dayDao.database, breakDao.database, gapDao.database,
            sprig.database, habits.database, weeklyGoalDao.database, weeklyEntryDao.database
        )
    }

    /// Returns the outputs produced, newest last. Empty when nothing was pending.
    ///
    /// A run that has started finishes even if the caller's task is cancelled, so days are never
    /// closed without their recap being handed over.
    public func runPending(_ notify: Bool = true) async throws -> [RolloverEngine.Output] {
        try await Task { try await self.runPendingNow(notify) }.value
    }

    private func runPendingNow(_ notify: Bool) async throws -> [RolloverEngine.Output] {
        await mutex.lock()
        defer { mutex.unlock() }
        let outputs = try await database.write { [sprig, habits, time] db -> [RolloverEngine.Output] in
            let settings = try KeptPreferences.currentSettings(db)
            if !settings.onboardingDone { return [] }
            let firstUse = settings.firstUseDate ?? time.today()
            let yesterday = time.today().minusDays(1)
            var state = try KeptPreferences.currentSprig(db)
            let pending = RolloverEngine.pendingDates(lastRolloverDate: state.lastRolloverDate, yesterday: yesterday, firstUseDate: firstUse)
            var outputs: [RolloverEngine.Output] = []
            for date in pending {
                let input = try Self.buildInput(db, time, date: date, lockFromMinute: settings.lockFromMinute, dueMinute: settings.dueMinute)
                let out = RolloverEngine.rollover(state: state, input: input)
                try Self.persist(db, sprig, out)
                state = out.state
                outputs.append(out)
            }
            // Make sure today has a live record, and that its counts match the habits as they are
            // now. A tick or an undo keeps them in step, but a change that removes a habit does not,
            // and tomorrow's rollover reads `habitsTotal` from this row: left stale, a day with every
            // remaining habit done would not count. Today's row is never finalized, so no closed
            // day is rewritten here.
            try habits.syncCounts(db, date: time.todayKey(), summary: nil)
            if notify && !outputs.isEmpty {
                let shown = RolloverEngine.recapDayFor(outputs)
                try KeptPreferences.updateSettings(db) { stored in
                    var withRecap = stored
                    withRecap.pendingRecapDate = shown.summary.date.description
                    return withRecap
                }
            }
            return outputs
        }
        for out in outputs { report(out) }
        if notify && !outputs.isEmpty {
            // After a gap, surface the day the streak was lost or shielded, not the last one (issue #16).
            let shown = RolloverEngine.recapDayFor(outputs)
            await recap.showRecap(summary: shown.summary, unlocks: outputs.flatMap(\.unlocks))
        }
        return outputs
    }

    /// The give-up time used is the one in effect right now, not the one that was set while the day
    /// was running: a day's completions are judged against the current setting (issue #7). A lock
    /// window that wraps midnight expires the next morning, which `GiveUpTime` resolves.
    private static func buildInput(_ db: Database, _ time: TimeSource, date: LocalDate, lockFromMinute: Int, dueMinute: Int) throws -> RolloverEngine.DayInput {
        let key = date.description
        let record = try DayRecordDao.get(db, key)
        let habitsTotal: Int
        if let recorded = record?.habitsTotal, recorded > 0 {
            habitsTotal = recorded
        } else {
            habitsTotal = try HabitDao.activeCount(db)
        }
        let entries = try HabitEntryDao.forDate(db, key)
        let dueMillis = GiveUpTime.instantFor(date: date, lockFromMinute: lockFromMinute, dueMinute: dueMinute, zone: time.zone()).toEpochMilli()
        let done = entries.filter { $0.completedAt != nil }.count
        let doneBeforeDue = entries.filter { entry in
            guard let at = entry.completedAt else { return false }
            return at < dueMillis
        }.count
        let gaps = try ProtectionGapDao.countForDate(db, key)
        let breaks = try LockBreakDao.forDate(db, key)
        let weekly = try weeklyOutcome(db, date: date, dueMillis: dueMillis)
        return RolloverEngine.DayInput(
            date: date,
            habitsDone: done,
            habitsDoneBeforeDue: doneBeforeDue,
            habitsTotal: habitsTotal,
            // Not kept on iPhone: the shields are the system's, so nothing here counts locked time.
            lockedMillis: 0,
            breaksUsed: breaks.count,
            writtenOff: breaks.contains(where: \.overCap) || (record?.writtenOff ?? false),
            unprotected: gaps > 0 || (record?.unprotected ?? false),
            weeklyDue: weekly.due,
            weeklyDoneBeforeDue: weekly.done,
            weeklyMissed: weekly.missed
        )
    }

    /// The must-do sessions of `date` (issue #165, story #176). Each goal's week is read as it
    /// stood on `date`, from the sessions logged up to that date, never as it stands on the day
    /// the rollover runs: a catch-up over several days, or over a Sunday, judges each day against
    /// its own week. A session counts for the day when it was logged before `dueMillis`, the same
    /// give-up instant the habits are held to.
    ///
    /// The goals are the active ones as they are now: nothing records what a goal's target was on
    /// a past day, or when a goal was deleted. A goal set after `date` is left out by the rules.
    private static func weeklyOutcome(_ db: Database, date: LocalDate, dueMillis: Int) throws -> WeeklyDayOutcome {
        let goals = try WeeklyGoalDao.active(db)
        if goals.isEmpty { return .none }
        let sessions = Dictionary(
            grouping: try WeeklyGoalEntryDao.between(db, from: WeeklyGoalRules.weekStart(date).description, to: date.description),
            by: \.goalId
        )
        return WeeklyDay.outcome(
            goals: goals.compactMap { g in
                // Nil only for a start date that cannot be read, which nothing here writes.
                guard let effectiveFrom = LocalDate.parse(g.effectiveFrom) else { return nil }
                var logged: [LocalDate: Int] = [:]
                for session in sessions[g.id] ?? [] {
                    if let day = LocalDate.parse(session.date) { logged[day] = session.completedAt }
                }
                return WeeklyDay.Goal(title: g.title, daysPerWeek: g.daysPerWeek, effectiveFrom: effectiveFrom, sessions: logged)
            },
            date: date,
            dueMillis: dueMillis
        )
    }

    /// One `rollover` per day closed, not per run: a phone that was off for three days closes three
    /// days and reports three (issue #10). `kept` is whether the day counted toward the streak, so
    /// a must-do day whose session was missed reports false (story #176).
    private func report(_ out: RolloverEngine.Output) {
        let s = out.summary
        analytics.capture(
            event: "rollover",
            properties: [
                "kept": .bool(s.countedForStreak),
                "protected": .bool(!s.unprotected),
                "streak": .int(s.streakEnd),
                "form": .string(Self.name(s.formEnd)),
            ]
        )
        if out.formAfter != out.formBefore {
            analytics.capture(
                event: "form_evolved",
                properties: ["from": .string(Self.name(out.formBefore)), "to": .string(Self.name(out.formAfter))]
            )
        }
    }

    /// The form's name as Android reports it: the enum constant in lower case ("sprig", "bud", …).
    private static func name(_ form: SprigForm) -> String {
        String(describing: form).lowercased()
    }

    private static func persist(_ db: Database, _ sprig: SprigRepository, _ out: RolloverEngine.Output) throws {
        let s = out.summary
        try DayRecordDao.upsert(
            db,
            DayRecordEntity(
                date: s.date.description,
                habitsDone: s.habitsDone,
                habitsTotal: s.habitsTotal,
                breaksUsed: s.breaksUsed,
                unprotected: s.unprotected,
                broken: s.broken,
                writtenOff: s.writtenOff,
                countedForStreak: s.countedForStreak,
                shieldConsumed: s.shieldConsumed,
                levelEnd: s.levelEnd,
                formId: s.formEnd.id,
                streakEnd: s.streakEnd,
                finalized: true,
                weeklyDue: s.weeklyDue,
                weeklyDone: s.weeklyDone,
                weeklyMissed: WeeklyMissedCopy.store(s.weeklyMissed)
            )
        )
        for unlock in out.unlocks {
            try sprig.insertUnlock(db, form: unlock.form, date: unlock.date, streak: unlock.streakAtUnlock, seen: false)
        }
        try KeptPreferences.updateSprig(db) { _ in out.state }
    }
}
