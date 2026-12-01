import Foundation
import KeptCore
import KeptData
import KeptLockCore
import Testing

// The planner's answers, case by case. The cases follow the Android tests of the same rules
// (`RulesTest`, `NightLockPolicyTest`, `WeeklyLockPolicyTest`, `PermissionGapTest`,
// `WatchdogNightTest`), asked here of `LockPlanner`, which is what the iPhone lock acts on.

/// Which lock holds: the daily lock inside its window, night lockdown inside its own, a break
/// pausing both.
struct LockPlannerHoldTests {
    @Test func aHabitLeftHoldsTheDailyLockFromTheLockStartToTheGiveUpTime() {
        let s = lockState()
        #expect(plan(s, at(6, 59)).reason == nil)
        #expect(plan(s, at(7, 0)).reason == .daily)
        #expect(plan(s, at(12, 0)).shielded)
        #expect(plan(s, at(20, 59)).reason == .daily)
        #expect(plan(s, at(21, 0)).reason == nil, "the give-up time ends it")
        #expect(!plan(s, at(23, 30)).shielded)
    }

    @Test func everyHabitDoneOpensTheApps() {
        let s = lockState(habits: 2, done: 2)
        #expect(plan(s, at(12, 0)).reason == nil)
        #expect(!plan(s, at(12, 0)).dailyLockActive)
        #expect(plan(lockState(habits: 2, done: 1), at(12, 0)).reason == .daily)
    }

    @Test func withNoHabitsAndNoGoalNothingLocks() {
        #expect(plan(lockState(habits: 0), at(12, 0)).reason == nil)
    }

    @Test func nothingLocksBeforeOnboardingIsDone() {
        let s = lockState(weekly: [goal(daysPerWeek: 7)], night: nightOn(), onboardingDone: false)
        #expect(plan(s, at(12, 0)).reason == nil)
        #expect(plan(s, at(23, 30)).reason == nil)
        #expect(plan(s, at(12, 0), access: .off).gap == nil)
        #expect(plan(s, at(12, 0)).schedules.isEmpty)
    }

    @Test func aDailyWindowThatWrapsMidnightHoldsThroughIt() {
        let s = lockState(lockFrom: 22 * 60, due: 6 * 60)
        #expect(plan(s, at(21, 59)).reason == nil)
        #expect(plan(s, at(22, 0)).reason == .daily)
        #expect(plan(s, at(23, 59)).reason == .daily)
        #expect(plan(s, at(0, 0)).reason == .daily)
        #expect(plan(s, at(5, 59)).reason == .daily)
        #expect(plan(s, at(6, 0)).reason == nil)
    }

    @Test func theWindowIsReadOnTheClockOfTheZoneGiven() {
        let tokyo = TimeZone(identifier: "Asia/Tokyo")!
        let s = lockState()
        // 22:30 GMT is 7:30 am in Tokyo: inside the window there, outside it in GMT.
        #expect(plan(s, at(22, 30), zone: tokyo).reason == .daily)
        #expect(plan(s, at(22, 30)).reason == nil)
    }

    // MARK: Night lockdown

    @Test func nightLockdown22To7HoldsFrom2200ThroughMidnightUntil700() {
        let s = lockState(habits: 1, done: 1, night: nightOn(from: 22 * 60, until: 7 * 60))
        #expect(plan(s, at(21, 59)).reason == nil)
        #expect(plan(s, at(22, 0)).reason == .night)
        #expect(plan(s, at(23, 59)).reason == .night)
        #expect(plan(s, at(0, 0)).reason == .night)
        #expect(plan(s, at(0, 5)).reason == .night)
        #expect(plan(s, at(6, 59)).reason == .night)
        #expect(plan(s, at(7, 0)).reason == nil)
    }

    @Test func midnightTo7IsOpenAt2359AndHeldFrom000To659() {
        let s = lockState(habits: 1, done: 1, night: nightOn(from: 0, until: 7 * 60))
        #expect(plan(s, at(23, 59)).reason == nil)
        #expect(plan(s, at(0, 0)).reason == .night)
        #expect(plan(s, at(6, 59)).reason == .night)
        #expect(plan(s, at(7, 0)).reason == nil)
    }

    @Test func nightLockdownIsOffUnlessTheSettingSaysOtherwise() {
        let s = lockState(habits: 1, done: 1)
        #expect(plan(s, at(23, 30)).reason == nil)
        #expect(plan(s, at(2, 0)).reason == nil)
    }

    @Test func nightLockdownHoldsWithEveryHabitDoneAndWithNone() {
        #expect(plan(lockState(habits: 3, done: 3, night: nightOn()), at(23, 30)).reason == .night)
        #expect(plan(lockState(habits: 0, night: nightOn()), at(23, 30)).reason == .night)
    }

    @Test func nightEndingDoesNotLiftAnUnfinishedDailyLock() {
        // A daily window that wraps midnight (8:00 pm to 8:00 am) around an 11:00 pm to 7:00 am night.
        let s = lockState(lockFrom: 20 * 60, due: 8 * 60, night: nightOn())
        #expect(plan(s, at(6, 59)).reason == .night)
        #expect(plan(s, at(7, 0)).reason == .daily)
        #expect(plan(s, at(7, 0)).shielded)
    }

    @Test func nightWinsWhenBothLocksHold() {
        let s = lockState(lockFrom: 20 * 60, due: 8 * 60, night: nightOn())
        let p = plan(s, at(23, 30))
        #expect(p.reason == .night)
        #expect(p.dailyLockActive, "the daily lock still holds underneath")
        #expect(p.kind == .night)
    }

    @Test func afterTheGiveUpTimeOnlyNightLockdownIsLeft() {
        let s = lockState(night: nightOn())
        let p = plan(s, at(23, 30))
        #expect(p.reason == .night)
        #expect(!p.dailyLockActive)
        #expect(plan(s, at(21, 30)).reason == nil, "between the give-up time and the shutdown time the apps are open")
    }

    // MARK: Weekly goals

    @Test func everyHabitDoneAndAMustDoSessionNotLoggedLocksInsideTheDailyWindow() {
        let s = lockState(habits: 1, done: 1, weekly: [goal(daysPerWeek: 4)])
        #expect(s.weeklyMustDoIncomplete)
        #expect(plan(s, at(7, 0)).reason == .daily)
        #expect(plan(s, at(9, 0)).dailyLockActive)
        #expect(plan(s, at(20, 59)).shielded)
    }

    @Test func aMustDoSessionIsOpenBeforeTheWindowAndAfterTheGiveUpTime() {
        let s = lockState(habits: 1, done: 1, weekly: [goal(daysPerWeek: 4)])
        #expect(plan(s, at(6, 59)).reason == nil)
        #expect(plan(s, at(21, 0)).reason == nil, "the give-up time ends it")
        #expect(plan(s, at(23, 30)).reason == nil)
    }

    @Test func loggingTheSessionUnlocksAndUndoBringsTheLockBack() {
        let before = lockState(habits: 0, weekly: [goal(daysPerWeek: 4)])
        let after = lockState(habits: 0, weekly: [goal(daysPerWeek: 4, done: [wednesday])])
        #expect(plan(before, at(9, 0)).reason == .daily)
        #expect(plan(after, at(9, 0)).reason == nil)
    }

    @Test func aGoalThatIsNotMustDoNeverLocks() {
        // Example B: 4 a week, one on Sunday; Monday has 6 days for 3.
        let monday = sunday.plusDays(1)
        #expect(plan(lockState(habits: 0, weekly: [goal(daysPerWeek: 4, today: monday, done: [sunday])]), at(9, 0, on: monday)).reason == nil)
        // Example D: 4 done by Thursday; Friday is free.
        let four: Set<LocalDate> = [sunday, sunday.plusDays(1), sunday.plusDays(2), sunday.plusDays(4)]
        let friday = sunday.plusDays(5)
        #expect(plan(lockState(habits: 0, weekly: [goal(daysPerWeek: 4, today: friday, done: four)]), at(9, 0, on: friday)).reason == nil)
        // A goal set today does not lock today, even at 7 a week.
        #expect(plan(lockState(habits: 0, weekly: [goal(daysPerWeek: 7, from: wednesday)]), at(9, 0)).reason == nil)
    }

    @Test func target7LocksEveryDayUntilThatDaysSessionIsLogged() {
        var logged: Set<LocalDate> = []
        for offset in 0...6 {
            let day = sunday.plusDays(offset)
            let before = lockState(habits: 0, weekly: [goal(daysPerWeek: 7, today: day, done: logged)])
            #expect(plan(before, at(9, 0, on: day)).reason == .daily, "day \(offset) before its session")
            logged.insert(day)
            let after = lockState(habits: 0, weekly: [goal(daysPerWeek: 7, today: day, done: logged)])
            #expect(plan(after, at(9, 0, on: day)).reason == nil, "day \(offset) after its session")
        }
    }

    @Test func aHabitAndAMustDoSessionEitherOneKeepsTheLockBothDoneLiftsIt() {
        let mustDo = [goal(daysPerWeek: 4)]
        let logged = [goal(daysPerWeek: 4, done: [wednesday])]
        #expect(plan(lockState(done: 0, weekly: mustDo), at(9, 0)).shielded)
        #expect(plan(lockState(done: 1, weekly: mustDo), at(9, 0)).shielded, "only the habit ticked")
        #expect(plan(lockState(done: 0, weekly: logged), at(9, 0)).shielded, "only the session logged")
        #expect(!plan(lockState(done: 1, weekly: logged), at(9, 0)).shielded)
    }

    @Test func nightLockdownWinsWhileItsWindowIsOpenThenTheWeeklyLockShows() {
        // Night 11:00 pm to 7:00 am beside a daily window moved to start at 6:00 am, so they overlap.
        let s = lockState(lockFrom: 6 * 60, habits: 1, done: 1, weekly: [goal(daysPerWeek: 4)], night: nightOn())
        let early = plan(s, at(6, 30))
        #expect(early.reason == .night)
        #expect(early.dailyLockActive)
        #expect(early.kind == .night)
        let morning = plan(s, at(7, 0))
        #expect(morning.reason == .daily)
        #expect(morning.kind == .weekly)
        // After the give-up time only night lockdown is left, and it is not the daily lock.
        let late = plan(s, at(23, 30))
        #expect(late.reason == .night)
        #expect(!late.dailyLockActive)
    }

    // MARK: The break pause

    @Test func aBreakPausesTheDailyLockAndItReturnsWhenTheBreakEnds() {
        let now = at(9, 0)
        let until = now.plusSeconds(600)
        let s = lockState(breakUntil: until)
        let paused = plan(s, now)
        #expect(paused.reason == nil)
        #expect(!paused.shielded)
        #expect(paused.pausedUntil == until)
        #expect(!paused.dailyLockActive, "a paused lock is not due, so it cannot open a gap")
        let back = plan(s, until.plusSeconds(1))
        #expect(back.reason == .daily)
        #expect(back.pausedUntil == nil)
        #expect(plan(s, until).reason == .daily, "the break is over at the instant it ends")
    }

    @Test func aBreakPausesAWeeklyOnlyLock() {
        let now = at(9, 0)
        let s = lockState(habits: 1, done: 1, weekly: [goal(daysPerWeek: 4)], breakUntil: now.plusSeconds(600))
        #expect(plan(s, now).reason == nil)
        #expect(plan(s, now).pausedUntil != nil)
        #expect(plan(s, now.plusSeconds(601)).reason == .daily)
    }

    @Test func aBreakPausesNightLockdownToo() {
        let now = at(23, 30)
        let s = lockState(habits: 1, done: 1, breakUntil: now.plusSeconds(900), night: nightOn())
        #expect(plan(s, now).reason == nil)
        #expect(plan(s, now).pausedUntil == now.plusSeconds(900))
        #expect(plan(s, now.plusSeconds(900)).reason == .night)
    }

    @Test func aBreakWithNothingToPauseIsNotAPause() {
        let now = at(9, 0)
        let done = lockState(habits: 1, done: 1, breakUntil: now.plusSeconds(600))
        #expect(plan(done, now).pausedUntil == nil)
        // A break that outlives the give-up time: after it, nothing is paused.
        let late = at(20, 50)
        let s = lockState(breakUntil: late.plusSeconds(1800))
        #expect(plan(s, late).pausedUntil != nil)
        #expect(plan(s, at(21, 5)).pausedUntil == nil)
        #expect(plan(s, at(21, 5)).reason == nil)
    }

    @Test func withNoBreakNothingIsPaused() {
        #expect(plan(lockState(), at(9, 0)).pausedUntil == nil)
        #expect(plan(lockState(), at(22, 0)).pausedUntil == nil)
    }
}

/// Which face the shield and the Locked screen show, and what the shield says on each.
struct LockPlannerFaceTests {
    @Test func whichFaceTheLockShows() {
        let mustDo = [goal(daysPerWeek: 4)]
        #expect(plan(lockState(habits: 1, done: 1, weekly: mustDo), at(9, 0)).kind == .weekly)
        #expect(plan(lockState(done: 0, weekly: mustDo), at(9, 0)).kind == .habits)
        #expect(plan(lockState(done: 0), at(9, 0)).kind == .habits)
        #expect(plan(lockState(habits: 1, done: 1), at(9, 0)).kind == .habits)
        #expect(plan(lockState(habits: 1, done: 1, weekly: mustDo, night: nightOn()), at(23, 30)).kind == .night)
        #expect(plan(lockState(done: 0, weekly: mustDo, night: nightOn()), at(23, 30)).kind == .night)
        // Night lockdown is switched on but its window is closed: the day's own face.
        #expect(plan(lockState(done: 0, night: nightOn()), at(9, 0)).kind == .habits)
    }

    @Test func theHabitsFaceNamesTheLockedApp() {
        let face = plan(lockState(), at(9, 0)).face
        #expect(face.headline == nil)
        #expect(face.title(app: "Chrome") == "Chrome can wait.")
        #expect(face.title(app: " Instagram ") == "Instagram can wait.")
        #expect(face.title(app: nil) == "This app can wait.")
        #expect(face.title(app: "  ") == "This app can wait.")
        #expect(face.line == "Finish your promised habits to unlock.")
        #expect(face.icon == .guard)
    }

    @Test func theNightFaceSaysWhenAppsOpen() {
        let face = plan(lockState(habits: 1, done: 1, night: nightOn()), at(23, 30)).face
        #expect(face.headline == "It's shutdown time.")
        #expect(face.title(app: "Chrome") == "It's shutdown time.")
        #expect(face.line == "Apps open at 7:00 am.")
        #expect(face.icon == .sleep)
        let earlier = plan(lockState(night: nightOn(from: 22 * 60, until: 6 * 60 + 30)), at(22, 15)).face
        #expect(earlier.line == "Apps open at 6:30 am.")
    }

    @Test func theWeeklyFaceIsTheWeeklyLockScreensHeadlineAndLine() {
        // Wednesday, 4 a week, nothing logged: 4 days left for 4.
        let face = plan(lockState(habits: 1, done: 1, weekly: [goal(daysPerWeek: 4)]), at(9, 0)).face
        #expect(face.headline == "4 days left, 4 to go.")
        #expect(face.line == "No exercise yet this week. Do today's session to unlock.")
        #expect(face.icon == .guard)
        #expect(face.title(app: "Chrome") == "4 days left, 4 to go.")
    }

    @Test func theWeeklyFaceCountsWhatIsDoneAndSaysWhenTheTargetIsOutOfReach() {
        // Example C: 4 a week, one session on Wednesday. Thursday has 3 days for 3.
        let thursday = sunday.plusDays(4)
        let onThursday = plan(lockState(habits: 0, weekly: [goal(daysPerWeek: 4, today: thursday, done: [wednesday])]), at(9, 0, on: thursday)).face
        #expect(onThursday.headline == "3 days left, 3 to go.")
        #expect(onThursday.line == "1 of 4 done. Do today's session to unlock.")
        // Friday, still one session: 2 days for 3.
        let friday = sunday.plusDays(5)
        let onFriday = plan(lockState(habits: 0, weekly: [goal(daysPerWeek: 4, today: friday, done: [wednesday])]), at(9, 0, on: friday)).face
        #expect(onFriday.headline == "2 days left, 3 to go.")
        #expect(onFriday.line == "You can't hit 4 this week, but today still counts.")
    }

    @Test func withTwoMustDoGoalsTheFirstStillHoldingIsTheOneNamed() {
        let read = goal("Read Dune", daysPerWeek: 7, id: 1)
        let run = goal("Run", daysPerWeek: 4, id: 2)
        let both = plan(lockState(habits: 0, weekly: [read, run]), at(9, 0)).face
        #expect(both.headline == "4 days left, 7 to go.")
        // Read is logged: Run is what holds now.
        let readDone = goal("Read Dune", daysPerWeek: 7, done: [wednesday], id: 1)
        let second = plan(lockState(habits: 0, weekly: [readDone, run]), at(9, 0)).face
        #expect(second.headline == "4 days left, 4 to go.")
        #expect(second.line == "No run yet this week. Do today's session to unlock.")
    }

    @Test func whileNothingHoldsTheFaceIsStillTheDaysOwn() {
        // The file the shield reads is never empty: before the window it already says what the
        // daily lock will say.
        #expect(plan(lockState(), at(6, 0)).face == .habits)
        #expect(plan(lockState(habits: 1, done: 1), at(12, 0)).face == .habits)
    }

    @Test func theShieldsButtonsAndPalette() {
        #expect(IPhoneCopy.shieldOpenKept == "Open KEPT")
        #expect(IPhoneCopy.shieldNotNow == "Not now")
        #expect(ShieldPalette.background == 0xFF2B_2760)
    }
}

/// A protection gap: Screen Time access off while the daily lock is due.
struct LockPlannerGapTests {
    @Test func aGapIsRecordedWhenAccessIsOffWhileTheDailyLockIsDue() {
        let now = at(9, 0)
        let gap = plan(lockState(), now, access: .off).gap
        #expect(gap == LockPlan.Gap(startMillis: now.toEpochMilli(), endMillis: now.toEpochMilli(), reason: "Screen Time access was off"))
    }

    @Test func noGapWhileAccessIsGranted() {
        #expect(plan(lockState(), at(9, 0), access: .granted).gap == nil)
    }

    @Test func anAnswerThatCannotBeTrustedIsNotAGap() {
        #expect(plan(lockState(), at(9, 0), access: .unknown).gap == nil)
    }

    @Test func noGapOutsideTheWindowOrOnceTheDayIsDone() {
        #expect(plan(lockState(), at(6, 59), access: .off).gap == nil)
        #expect(plan(lockState(), at(21, 0), access: .off).gap == nil)
        #expect(plan(lockState(habits: 1, done: 1), at(9, 0), access: .off).gap == nil)
        #expect(plan(lockState(habits: 0), at(9, 0), access: .off).gap == nil)
    }

    @Test func nothingIsRecordedForAccessThatIsOffOnlyWhileNightLockdownHolds() {
        // 2 am, the habit undone but the daily window closed at 9 pm: only night lockdown holds.
        let s = lockState(night: nightOn())
        let p = plan(s, at(2, 0), access: .off)
        #expect(p.reason == .night)
        #expect(!p.dailyLockActive)
        #expect(p.gap == nil)
        #expect(plan(lockState(habits: 1, done: 1, night: nightOn()), at(23, 30), access: .off).gap == nil)
    }

    @Test func whileBothLocksHoldTheDailyLockStillDecidesTheGap() {
        // A daily window that wraps midnight and overlaps the night window, the habit undone.
        let s = lockState(lockFrom: 20 * 60, due: 8 * 60, night: nightOn())
        let p = plan(s, at(2, 0), access: .off)
        #expect(p.reason == .night)
        #expect(p.gap != nil)
    }

    @Test func aWeeklyOnlyDailyLockOpensAGapUnlikeNightLockdownAlone() {
        let weekly = lockState(habits: 1, done: 1, weekly: [goal(daysPerWeek: 4)])
        #expect(plan(weekly, at(9, 0), access: .off).gap != nil)
        // Logging the session ends the daily lock, and with it the gap.
        let logged = lockState(habits: 1, done: 1, weekly: [goal(daysPerWeek: 4, done: [wednesday])])
        #expect(plan(logged, at(9, 5), access: .off).gap == nil)
        // Night lockdown alone, after the give-up time, opens none.
        let nightOnly = lockState(habits: 1, done: 1, weekly: [goal(daysPerWeek: 4)], night: nightOn())
        #expect(plan(nightOnly, at(23, 30), access: .off).gap == nil)
    }

    @Test func aBreakOpensNoGap() {
        let now = at(9, 0)
        #expect(plan(lockState(breakUntil: now.plusSeconds(600)), now, access: .off).gap == nil)
        #expect(plan(lockState(breakUntil: now.plusSeconds(600)), now.plusSeconds(601), access: .off).gap != nil)
    }

    @Test func aDayAlreadyMarkedIsNotMarkedAgain() {
        #expect(plan(lockState(unprotectedToday: true), at(9, 0), access: .off).gap == nil)
    }
}

/// The next moment the plan can change by the clock alone.
struct LockPlannerNextChangeTests {
    @Test func theNextChangeIsTheNextEdgeOfTheDailyWindow() {
        let s = lockState()
        #expect(plan(s, at(6, 0)).nextChange == at(7, 0))
        #expect(plan(s, at(6, 59).plusSeconds(59)).nextChange == at(7, 0))
        #expect(plan(s, at(7, 0)).nextChange == at(21, 0), "the edge it is on is behind it")
        #expect(plan(s, at(20, 59)).nextChange == at(21, 0))
    }

    @Test func midnightIsAChangeBecauseANewDaysHabitsStartUndone() {
        #expect(plan(lockState(), at(21, 0)).nextChange == at(0, 0, on: wednesday.plusDays(1)))
        #expect(plan(lockState(), at(0, 0)).nextChange == at(7, 0))
    }

    @Test func theNightWindowsEdgesCountOnlyWhileNightLockdownIsOn() {
        #expect(plan(lockState(night: nightOn()), at(21, 0)).nextChange == at(23, 0))
        #expect(plan(lockState(lockFrom: 8 * 60, night: nightOn()), at(0, 0)).nextChange == at(7, 0))
        #expect(plan(lockState(lockFrom: 8 * 60), at(0, 0)).nextChange == at(8, 0))
    }

    @Test func theEndOfARunningBreakIsAChange() {
        let until = at(9, 30).plusMillis(700)
        #expect(plan(lockState(breakUntil: until), at(9, 10)).nextChange == until)
        #expect(plan(lockState(breakUntil: until), until).nextChange == at(21, 0))
    }

    @Test func theEdgesAreOnTheLocalClock() {
        let tokyo = TimeZone(identifier: "Asia/Tokyo")!
        // 21:00 GMT is 6:00 am in Tokyo: the lock starts there an hour later.
        #expect(plan(lockState(), at(21, 0), zone: tokyo).nextChange == at(22, 0))
    }

    @Test func beforeOnboardingNothingIsComing() {
        #expect(plan(lockState(onboardingDone: false), at(6, 0)).nextChange == nil)
    }
}

/// The plan carries the schedules for the settings it was made from.
struct LockPlannerScheduleTests {
    @Test func thePlanCarriesTheSchedulesOfItsSettings() {
        let now = at(9, 0)
        let s = lockState(breakUntil: now.plusSeconds(1800), night: nightOn())
        #expect(plan(s, now).schedules == LockSchedules.of(settings: s.settings, breakActiveUntil: s.breakActiveUntil, now: now, zone: .gmt))
        #expect(plan(s, now).schedules.map(\.name) == ["kept.daily", "kept.night", "kept.night.2", "kept.breakEnd", "kept.rollover"])
    }

    @Test func theSchedulesDoNotDependOnWhetherTheDayIsDone() {
        // The window's wake-ups are needed every day, done or not: tomorrow's habits start undone.
        #expect(plan(lockState(habits: 1, done: 1), at(9, 0)).schedules == plan(lockState(), at(9, 0)).schedules)
        #expect(plan(lockState(), at(9, 0), access: .off).schedules == plan(lockState(), at(9, 0)).schedules)
    }
}
