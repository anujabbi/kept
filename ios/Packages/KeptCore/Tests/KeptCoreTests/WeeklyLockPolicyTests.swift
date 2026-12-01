import Testing
@testable import KeptCore

/// Port of `WeeklyLockPolicyTest.kt`. The weekly term of the daily lock (issue #165, story #175):
/// `(habitsIncomplete || weeklyMustDoIncomplete) && isWindowActive`, still OR-ed with night
/// lockdown. The flag comes from `WeeklyGoalRules.Week.isMustDay`, so the worked examples are
/// run through the rules and then through the policy.
struct WeeklyLockPolicyTests {
    private let now = Instant.parse("2026-11-25T12:00:00Z")
    private let hard: Set<String> = ["com.android.dialer"]
    private let sunday = LocalDate.of(2026, 11, 22)
    private var wednesday: LocalDate { sunday.plusDays(3) }
    private let longAgo = LocalDate.of(2026, 11, 1)

    /// 7:00 am to 9:00 pm, every habit done, night lockdown off.
    private func snap(
        weekly: Bool,
        habitsIncomplete: Bool = false,
        breakUntil: Instant? = nil,
        night: Bool = false,
        onboardingDone: Bool = true,
        exceptions: Set<String> = []
    ) -> LockPolicy.Snapshot {
        LockPolicy.Snapshot(
            lockFromMinute: 7 * 60, dueMinute: 21 * 60, habitsIncomplete: habitsIncomplete, breakActiveUntil: breakUntil,
            hardAllowlist: hard, userExceptions: exceptions, launchable: nil, onboardingDone: onboardingDone,
            nightEnabled: night, weeklyMustDoIncomplete: weekly
        )
    }

    private func week(_ target: Int, _ today: LocalDate, done: [LocalDate], from: LocalDate? = nil) -> WeeklyGoalRules.Week {
        WeeklyGoalRules.week(
            goal: WeeklyGoalRules.Goal(daysPerWeek: target, effectiveFrom: from ?? longAgo), sessionDates: Set(done), today: today
        )
    }

    private func week(_ target: Int, _ today: LocalDate, _ done: LocalDate..., from: LocalDate? = nil) -> WeeklyGoalRules.Week {
        week(target, today, done: done, from: from)
    }

    private func locks(_ w: WeeklyGoalRules.Week, at: LocalTime = LocalTime.of(9, 0)) -> Bool {
        LockPolicy.shouldLock(pkg: "com.instagram.android", now: now, localTime: at, s: snap(weekly: w.isMustDay))
    }

    @Test func theNewSnapshotFieldIsOffUnlessAGoalSaysOtherwise() {
        let s = LockPolicy.Snapshot(
            lockFromMinute: 420, dueMinute: 1260, habitsIncomplete: false, breakActiveUntil: nil, hardAllowlist: hard,
            userExceptions: [], launchable: nil
        )
        #expect(!s.weeklyMustDoIncomplete)
        #expect(!LockPolicy.isLockActive(now: now, localTime: LocalTime.of(9, 0), s: s))
    }

    @Test func allHabitsDoneAndAMustDoSessionNotLoggedLocksInsideTheDailyWindow() {
        let s = snap(weekly: true)
        #expect(LockPolicy.isDailyLockActive(now: now, localTime: LocalTime.of(7, 0), s: s))
        #expect(LockPolicy.isLockActive(now: now, localTime: LocalTime.of(9, 0), s: s))
        #expect(LockPolicy.shouldLock(pkg: "com.instagram.android", now: now, localTime: LocalTime.of(20, 59), s: s))
        #expect(LockPolicy.lockReason(now: now, localTime: LocalTime.of(9, 0), s: s) == .daily)
    }

    @Test func itIsUnlockedBeforeTheWindowAndAfterTheGiveUpTime() {
        let s = snap(weekly: true)
        #expect(!LockPolicy.isLockActive(now: now, localTime: LocalTime.of(6, 59), s: s))
        #expect(!LockPolicy.isLockActive(now: now, localTime: LocalTime.of(21, 0), s: s), "the give-up time ends it")
        #expect(!LockPolicy.shouldLock(pkg: "com.instagram.android", now: now, localTime: LocalTime.of(23, 30), s: s))
        #expect(LockPolicy.lockReason(now: now, localTime: LocalTime.of(21, 0), s: s) == nil)
    }

    @Test func loggingTheSessionUnlocks() {
        let before = week(4, wednesday)
        #expect(before.isMustDay)
        #expect(locks(before))
        let after = week(4, wednesday, wednesday)
        #expect(!after.isMustDay)
        #expect(!locks(after))
    }

    @Test func undoBringsTheLockBack() {
        #expect(!locks(week(4, wednesday, wednesday)))
        #expect(locks(week(4, wednesday)))
    }

    @Test func aGoalThatIsNotMustDoNeverLocks() {
        // Example B: 4 a week, one on Sunday, Monday has 6 days for 3.
        #expect(!locks(week(4, sunday.plusDays(1), sunday)))
        // Example D: 4 done by Thursday, Friday and Saturday are free.
        let four = [sunday, sunday.plusDays(1), sunday.plusDays(2), sunday.plusDays(4)]
        #expect(!locks(week(4, sunday.plusDays(5), done: four)))
        #expect(!locks(week(4, sunday.plusDays(6), done: four)))
        // The next Sunday of example C: a new week, 7 days for 4.
        #expect(!locks(week(4, sunday.plusDays(7), wednesday)))
    }

    @Test func exampleCLocksThursdayAndFriday() {
        #expect(locks(week(4, sunday.plusDays(4), wednesday)))
        let friday = week(4, sunday.plusDays(5), wednesday)
        #expect(locks(friday))
        #expect(!friday.canStillHitTarget)
    }

    @Test func target7LocksEveryDayUntilThatDaysSessionIsLogged() {
        var logged: [LocalDate] = []
        for d in 0...6 {
            let day = sunday.plusDays(d)
            #expect(locks(week(7, day, done: logged)), "day \(d) before its session")
            logged.append(day)
            #expect(!locks(week(7, day, done: logged)), "day \(d) after its session")
        }
    }

    @Test func aGoalCreatedTodayDoesNotLockTodayEvenAt7AWeek() {
        #expect(!locks(week(7, wednesday, from: wednesday)))
        #expect(!locks(week(4, wednesday, from: wednesday)))
        // Thursday, with nothing logged: 3 days for the reduced target of 3.
        #expect(locks(week(4, wednesday.plusDays(1), from: wednesday)))
    }

    @Test func raisingATargetCanMakeTodayAMustDoDay() {
        #expect(!locks(week(2, wednesday)))
        #expect(locks(week(4, wednesday)))
    }

    @Test func loweringItLiftsTheLockOnlyWhenFewerAreNeededThanDaysAreLeft() {
        #expect(locks(week(4, wednesday)))
        #expect(!locks(week(2, wednesday)), "4 to 2: needs 2, 4 days left")
        #expect(locks(week(4, wednesday)), "7 to 4: still needs 4 in 4 days")
    }

    @Test func aBreakPausesItAndItReturnsWhenTheBreakEnds() {
        let s = snap(weekly: true, breakUntil: now.plusSeconds(600))
        #expect(!LockPolicy.isLockActive(now: now, localTime: LocalTime.of(9, 0), s: s))
        #expect(LockPolicy.isLockActive(now: now.plusSeconds(601), localTime: LocalTime.of(9, 11), s: s))
    }

    @Test func essentialsAndExceptionsStillOpen() {
        let s = snap(weekly: true, exceptions: ["com.spotify.music"])
        #expect(!LockPolicy.shouldLock(pkg: "com.android.dialer", now: now, localTime: LocalTime.of(9, 0), s: s))
        #expect(!LockPolicy.shouldLock(pkg: "com.spotify.music", now: now, localTime: LocalTime.of(9, 0), s: s))
        #expect(LockPolicy.shouldLock(pkg: "com.instagram.android", now: now, localTime: LocalTime.of(9, 0), s: s))
        #expect(
            !LockPolicy.lockScreenShouldStay(pkg: "com.spotify.music", now: now, localTime: LocalTime.of(9, 0), s: s),
            "an exception added while the screen is up takes it down"
        )
        #expect(LockPolicy.lockScreenShouldStay(pkg: "com.instagram.android", now: now, localTime: LocalTime.of(9, 0), s: s))
    }

    @Test func nothingLocksBeforeOnboardingIsDone() {
        #expect(!LockPolicy.isLockActive(now: now, localTime: LocalTime.of(9, 0), s: snap(weekly: true, onboardingDone: false)))
    }

    @Test func aHabitAndAMustDoSessionEitherOneKeepsTheLockBothDoneLiftsIt() {
        let at = LocalTime.of(9, 0)
        #expect(LockPolicy.isLockActive(now: now, localTime: at, s: snap(weekly: true, habitsIncomplete: true)))
        #expect(LockPolicy.isLockActive(now: now, localTime: at, s: snap(weekly: true, habitsIncomplete: false)), "only the habit ticked")
        #expect(LockPolicy.isLockActive(now: now, localTime: at, s: snap(weekly: false, habitsIncomplete: true)), "only the session logged")
        #expect(!LockPolicy.isLockActive(now: now, localTime: at, s: snap(weekly: false, habitsIncomplete: false)))
    }

    @Test func nightLockdownWinsWhileItsWindowIsOpenThenTheWeeklyLockShows() {
        // Night 11:00 pm to 7:00 am, daily 7:00 am to 9:00 pm, moved so they overlap: daily from 6:00.
        let s = copy(snap(weekly: true, night: true)) { $0.lockFromMinute = 6 * 60 }
        #expect(LockPolicy.lockReason(now: now, localTime: LocalTime.of(6, 30), s: s) == .night)
        #expect(LockPolicy.isDailyLockActive(now: now, localTime: LocalTime.of(6, 30), s: s))
        #expect(LockPolicy.lockReason(now: now, localTime: LocalTime.of(7, 0), s: s) == .daily)
        // After the give-up time only night lockdown is left, and it is not the daily lock.
        #expect(LockPolicy.lockReason(now: now, localTime: LocalTime.of(23, 30), s: s) == .night)
        #expect(!LockPolicy.isDailyLockActive(now: now, localTime: LocalTime.of(23, 30), s: s))
    }

    @Test func aWeeklyOnlyDailyLockOpensAPermissionGapUnlikeNightLockdownAlone() {
        let weekly = LockPolicy.isDailyLockActive(now: now, localTime: LocalTime.of(9, 0), s: snap(weekly: true))
        let open = PermissionGap.step(openSince: nil, dailyLockActive: weekly, permissionsGranted: false, now: 1_000)
        #expect(open.openSince == 1_000)
        // Logging the session ends the daily lock, which closes the gap for recording.
        let logged = LockPolicy.isDailyLockActive(now: now, localTime: LocalTime.of(9, 5), s: snap(weekly: false))
        #expect(
            PermissionGap.step(openSince: open.openSince, dailyLockActive: logged, permissionsGranted: false, now: 5_000).closed
                == PermissionGap.Closed(startMillis: 1_000, endMillis: 5_000)
        )
        // Night lockdown alone opens none.
        let nightOnly = LockPolicy.isDailyLockActive(now: now, localTime: LocalTime.of(23, 30), s: snap(weekly: true, night: true))
        #expect(PermissionGap.step(openSince: nil, dailyLockActive: nightOnly, permissionsGranted: false, now: 9_000).openSince == nil)
    }

    @Test func aDeadServiceDuringAWeeklyOnlyLockIsAGapWhenThePhoneWasUsed() {
        let daily = LockPolicy.isDailyLockActive(now: now, localTime: LocalTime.of(9, 0), s: snap(weekly: true))
        let input = GapRules.Input(
            lockShouldBeActive: true, lockPermissionsGranted: true, heartbeatMillis: 0, nowMillis: 10 * 60_000,
            everHeartbeat: true, screenInUseAtMillis: [5 * 60_000], lockedAppResumedDuringWindow: false,
            dailyLockActive: daily
        )
        #expect(GapRules.evaluate(input) == .gapScreenOn)
    }

    @Test func theLockScreenStaysLockedForAFinishedDayWhileAMustDoSessionIsLeft() {
        func mode(lockActive: Bool, weekly: Bool, onTime: Bool = true) -> LockMode {
            LockMode.of(
                loaded: true, lockActive: lockActive, blockedStillLocked: lockActive, allDoneOnTime: onTime, weeklyMustDoIncomplete: weekly
            )
        }
        #expect(mode(lockActive: true, weekly: true) == .locked)
        #expect(mode(lockActive: false, weekly: false) == .open, "logged: the day is finished, so it opens")
        #expect(mode(lockActive: false, weekly: true) == .dismiss, "the give-up time passed with the session not logged")
        #expect(mode(lockActive: false, weekly: false, onTime: false) == .dismiss, "habits ticked late, session logged")
    }

    @Test func whichFaceTheLockScreenShows() {
        #expect(LockScreenKind.of(night: false, habitsIncomplete: false, weeklyMustDoIncomplete: true) == .weekly)
        #expect(LockScreenKind.of(night: false, habitsIncomplete: true, weeklyMustDoIncomplete: true) == .habits)
        #expect(LockScreenKind.of(night: false, habitsIncomplete: true, weeklyMustDoIncomplete: false) == .habits)
        #expect(LockScreenKind.of(night: false, habitsIncomplete: false, weeklyMustDoIncomplete: false) == .habits)
        #expect(LockScreenKind.of(night: true, habitsIncomplete: false, weeklyMustDoIncomplete: true) == .night)
        #expect(LockScreenKind.of(night: true, habitsIncomplete: true, weeklyMustDoIncomplete: true) == .night)
    }

    @Test func todayCountsOnAMustDoDayBeforeAndAfterItsSessionAndOnNoOtherDay() {
        #expect(week(4, wednesday).todayCounts)
        let logged = week(4, wednesday, wednesday)
        #expect(!logged.isMustDay)
        #expect(logged.todayCounts, "the row stays on the lock screen so it can be undone")
        #expect(!week(4, sunday.plusDays(1), sunday).todayCounts)
        #expect(
            !week(4, sunday.plusDays(1), sunday, sunday.plusDays(1)).todayCounts, "a free day's session does not make it a must-do day"
        )
        #expect(!week(7, wednesday, wednesday, from: wednesday).todayCounts, "the creation day")
        #expect(!week(2, wednesday, sunday, sunday.plusDays(1)).todayCounts, "a complete week")
    }
}
