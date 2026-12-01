import Testing
@testable import KeptCore

/// Port of `WeeklyLockCopyTest.kt`. What the weekly lock screen, the notifications, Home and the
/// edit confirm say (issue #165, story #175), for the issue's worked examples. Week of Sunday 22
/// November 2026.
struct WeeklyLockCopyTests {
    private let sunday = LocalDate.of(2026, 11, 22)
    private var wednesday: LocalDate { sunday.plusDays(3) }
    private var thursday: LocalDate { sunday.plusDays(4) }
    private var friday: LocalDate { sunday.plusDays(5) }
    private var saturday: LocalDate { sunday.plusDays(6) }
    private let longAgo = LocalDate.of(2026, 11, 1)

    private func week(_ target: Int, _ today: LocalDate, done: [LocalDate], from: LocalDate? = nil) -> WeeklyGoalRules.Week {
        WeeklyGoalRules.week(
            goal: WeeklyGoalRules.Goal(daysPerWeek: target, effectiveFrom: from ?? longAgo), sessionDates: Set(done), today: today
        )
    }

    private func week(_ target: Int, _ today: LocalDate, _ done: LocalDate..., from: LocalDate? = nil) -> WeeklyGoalRules.Week {
        week(target, today, done: done, from: from)
    }

    private func screen(
        _ target: Int, _ today: LocalDate, done: [LocalDate], activity: String = "Exercise", goalTarget: String? = nil
    ) -> WeeklyLockScreen {
        WeeklyLockScreen.of(activity: activity, week: week(target, today, done: done), daysPerWeek: target, goalTarget: goalTarget)
    }

    private func screen(
        _ target: Int, _ today: LocalDate, _ done: LocalDate..., activity: String = "Exercise", goalTarget: String? = nil
    ) -> WeeklyLockScreen {
        screen(target, today, done: done, activity: activity, goalTarget: goalTarget)
    }

    /// The count's no-break spaces read as spaces.
    private func plain(_ s: String) -> String { s.plain(WeeklyLockCopy.nbsp) }

    // --- the weekly lock screen ---

    @Test func exampleAWednesdayNothingLogged() {
        let s = screen(4, wednesday)
        #expect(s.headline == "4 days left, 4 to go.")
        #expect(s.line == "No exercise yet this week. Do today's session to unlock.")
        #expect(plain(s.summary) == "Exercise · 0 of 4")
        #expect(s.activity == "Exercise")
        #expect(s.hint == "Skip today and tomorrow locks too.")
        #expect(s.button == "Mark today's exercise done")
        #expect(WeeklyLockCopy.chip == "Weekly goal")
        #expect(WeeklyLockCopy.section == "This week")
        #expect(WeeklyLockCopy.today == "Today")
    }

    @Test func theStripRunsSundayToSaturdayWithSkippedTodayAndComingUp() {
        let s = screen(4, wednesday)
        #expect(s.days.map(\.label) == ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"])
        #expect(s.days.map(\.state) == [.skipped, .skipped, .skipped, .today, .comingUp, .comingUp, .comingUp])
        #expect(s.days.map(\.isToday) == [false, false, false, true, false, false, false])
        #expect(s.days[3].spoken == "Wednesday, today, not done yet")
    }

    @Test func exampleCThursdayAfterWednesdaysSession() {
        let s = screen(4, thursday, wednesday)
        #expect(s.headline == "3 days left, 3 to go.")
        #expect(s.line == "1 of 4 done. Do today's session to unlock.")
        #expect(plain(s.summary) == "Exercise · 1 of 4")
        #expect(s.days[3].state == .done)
        #expect(s.days[4].state == .today)
    }

    @Test func exampleCFridayWithThursdaySkippedSaysTheTargetIsOutOfReach() {
        let s = screen(4, friday, wednesday)
        #expect(s.headline == "2 days left, 3 to go.")
        #expect(s.line == "You can't hit 4 this week, but today still counts.")
        #expect(s.hint == "Skip today and tomorrow locks too.")
        #expect(s.days[4].state == .skipped)
    }

    @Test func outOfReachWithNothingDoneStillSaysSo() {
        #expect(screen(4, friday).line == "You can't hit 4 this week, but today still counts.")
    }

    @Test func singularOnASaturday() {
        let s = screen(4, saturday, sunday, sunday.plusDays(1), sunday.plusDays(2))
        #expect(s.headline == "1 day left, 1 to go.")
        #expect(s.line == "3 of 4 done. Do today's session to unlock.")
    }

    @Test func aSaturdayThatCannotMakeItIsStillSingularForTheDay() {
        #expect(screen(4, saturday, wednesday).headline == "1 day left, 3 to go.")
    }

    @Test func theHintIsLeftOutWhenTomorrowWouldNotLock() {
        // Saturday: tomorrow is a new week, 7 days for 4.
        #expect(screen(4, saturday, sunday, sunday.plusDays(1), sunday.plusDays(2)).hint == nil)
        // A 7-day goal locks on its Sunday too.
        let six = (0...5).map { sunday.plusDays($0) }
        #expect(screen(7, saturday, done: six).hint == "Skip today and tomorrow locks too.")
    }

    @Test func theFirstPartialWeekUsesItsReducedTarget() {
        // Set on Wednesday at 4 a week: Thursday needs 3 in 3 days.
        let s = WeeklyLockScreen.of(activity: "Exercise", week: week(4, thursday, from: wednesday), daysPerWeek: 4)
        #expect(s.headline == "3 days left, 3 to go.")
        #expect(plain(s.summary) == "Exercise · 0 of 3")
        #expect(s.days.prefix(5).map(\.state) == [.notCounted, .notCounted, .notCounted, .notCounted, .today])
    }

    @Test func theTodayRowAndTheHabitsFacesWeeklyRowCarryTheTargetAndReadAsBeforeWithoutOne() {
        #expect(plain(screen(4, wednesday, goalTarget: "30\(WeeklyLockCopy.nbsp)min").todayDetail) == "Today · 30 min")
        #expect(screen(4, wednesday).todayDetail == "Today")
        #expect(plain(screen(4, wednesday, goalTarget: "30 min").summary) == "Exercise · 0 of 4", "the summary keeps its cadence")
        #expect(plain(WeeklyLockCopy.rowDetail("30\(WeeklyLockCopy.nbsp)min")) == "This week · 30 min")
        #expect(WeeklyLockCopy.rowDetail(nil) == "This week")
    }

    @Test func anActivityReadsAsPartOfTheSentence() {
        #expect(WeeklyLockCopy.inSentence("Exercise") == "exercise")
        #expect(WeeklyLockCopy.inSentence("Tidy room") == "tidy room")
        #expect(WeeklyLockCopy.inSentence("Read Dune") == "read Dune")
        #expect(WeeklyLockCopy.inSentence("TV-free night") == "TV-free night")
        #expect(WeeklyLockCopy.inSentence(" yoga ") == "yoga")
        #expect(WeeklyLockCopy.markDone("Tidy room") == "Mark today's tidy room done")
        #expect(
            WeeklyLockCopy.line(activity: "TV-free night", done: 0, target: 4, canStillHitTarget: true)
                == "No TV-free night yet this week. Do today's session to unlock."
        )
    }

    @Test func theSummaryKeepsTheActivityAsWrittenAndTheCountOnOneLine() {
        #expect(WeeklyLockCopy.summary(activity: "Tidy room", done: 2, target: 5) == "Tidy room · 2\u{00A0}of\u{00A0}5")
    }

    @Test func sprigStandsBesideTheWeeklyWordsBelowFontScale15AndStepsAsideFromThere() {
        #expect(LockSprig.weeklyShowsSprig(1))
        #expect(LockSprig.weeklyShowsSprig(1.3))
        #expect(!LockSprig.weeklyShowsSprig(1.5))
        #expect(!LockSprig.weeklyShowsSprig(2))
    }

    // --- the must-do notification's words ---

    @Test func exampleAsNotification() {
        let w = week(4, wednesday)
        #expect(MustDoNotice.title(activity: "Exercise", done: w.done, target: w.target) == "No exercise yet this week")
        #expect(
            MustDoNotice.body(remaining: w.remaining, needed: w.needed)
                == "Only 4 days left and you need 4. Your apps are locked until today's session is done."
        )
    }

    @Test func theTitleIsProgressAwareOnceASessionIsLogged() {
        let w = week(4, thursday, wednesday)
        #expect(MustDoNotice.title(activity: "Exercise", done: w.done, target: w.target) == "1 of 4 exercise so far this week")
        #expect(
            MustDoNotice.body(remaining: w.remaining, needed: w.needed)
                == "Only 3 days left and you need 3. Your apps are locked until today's session is done."
        )
    }

    @Test func theBodyIsSingularOnASaturdayAndPlainWhenTheWeekIsLost() {
        #expect(
            MustDoNotice.body(remaining: 1, needed: 1) == "Only 1 day left and you need 1. Your apps are locked until today's session is done."
        )
        #expect(
            MustDoNotice.body(remaining: 2, needed: 3) == "Only 2 days left and you need 3. Your apps are locked until today's session is done."
        )
    }

    // --- the foreground notification ---

    private func notice(
        habitsTotal: Int = 1,
        habitsLeft: Int = 1,
        weeklyLeft: Int = 0,
        active: Bool = true,
        allDoneOnTime: Bool = false,
        night: Bool = false,
        breakUntil: String? = nil,
        onboardingDone: Bool = true,
        weeklyMissed: Int = 0
    ) -> Pair<String, String> {
        Pair(
            LockNotice.of(
                LockNotice.Input(
                    onboardingDone: onboardingDone, night: night, nightUntilMinute: 7 * 60, breakUntil: breakUntil,
                    habitsTotal: habitsTotal, habitsLeft: habitsLeft, allDoneOnTime: allDoneOnTime, weeklyLeft: weeklyLeft,
                    weeklyMissed: weeklyMissed, dailyLockActive: active, lockFromMinute: 7 * 60, dueMinute: 21 * 60
                )
            )
        )
    }

    @Test func afterTheGiveUpTimeAMissedMustDoSessionIsNotAKeptPromiseInTheShade() {
        // Habits in time, the session not: no "Promise kept.", and not the habits' "ticked after" line either.
        #expect(
            notice(habitsLeft: 0, active: false, allDoneOnTime: true, weeklyMissed: 1)
                == Pair("All habits done", "A weekly session wasn't logged in time, so today is missed.")
        )
        // The habits were late as well: their own line. A habit still left: the count, as before.
        #expect(
            notice(habitsLeft: 0, active: false, weeklyMissed: 1) == Pair("All habits done", "Ticked after the give-up time, so today is missed.")
        )
        #expect(notice(active: false, weeklyMissed: 1).first == "1 habit left today")
    }

    @Test func aMustDoSessionIsMissedOnlyOnceTheGiveUpTimeHasPassedWithoutIt() {
        let due = 1_000
        // One goal not logged, one logged a moment before the give-up time, one at it.
        let logged: [Int?] = [nil, due - 1, due]
        #expect(WeeklyHold.missed(loggedAt: logged, pastDue: false, dueMillis: due) == 0, "nothing is lost before the give-up time")
        #expect(WeeklyHold.missed(loggedAt: logged, pastDue: true, dueMillis: due) == 2)
        #expect(WeeklyHold.missed(loggedAt: [due - 1], pastDue: true, dueMillis: due) == 0)
        #expect(WeeklyHold.missed(loggedAt: [], pastDue: true, dueMillis: due) == 0, "no must-do goal today")
        #expect(WeeklyHold.allInTime(loggedAt: [], dueMillis: due))
        #expect(WeeklyHold.allInTime(loggedAt: [due - 1, 0], dueMillis: due))
        #expect(!WeeklyHold.allInTime(loggedAt: [due - 1, nil], dueMillis: due))
        #expect(!WeeklyHold.allInTime(loggedAt: [due], dueMillis: due))
    }

    @Test func theForegroundNotificationCountsAHabitAndAWeeklySession() {
        #expect(notice(weeklyLeft: 1) == Pair("1 habit and 1 weekly session left today", "Apps locked until 9:00 pm"))
        #expect(notice(habitsTotal: 3, habitsLeft: 2, weeklyLeft: 2).first == "2 habits and 2 weekly sessions left today")
        #expect(LockNotice.left(habits: 1, weekly: 1) == "1 habit and 1 weekly session left today")
    }

    @Test func withTheHabitsDoneItCountsTheWeeklySessionAlone() {
        #expect(
            notice(habitsLeft: 0, weeklyLeft: 1, allDoneOnTime: true) == Pair("1 weekly session left today", "Apps locked until 9:00 pm")
        )
        #expect(notice(habitsLeft: 0, weeklyLeft: 2, allDoneOnTime: true).first == "2 weekly sessions left today")
        #expect(
            notice(habitsLeft: 0, weeklyLeft: 1, active: false, allDoneOnTime: true)
                == Pair("1 weekly session left today", "Apps lock at 7:00 am")
        )
        #expect(notice(habitsTotal: 0, habitsLeft: 0, weeklyLeft: 1).first == "1 weekly session left today", "with no habits at all")
    }

    @Test func withNoWeeklySessionLeftItReadsAsItDidBeforeWeeklyGoals() {
        #expect(notice() == Pair("1 habit left today", "Apps locked until 9:00 pm"))
        #expect(notice(habitsTotal: 2, habitsLeft: 2, active: false) == Pair("2 habits left today", "Apps lock at 7:00 am"))
        #expect(notice(habitsLeft: 0, allDoneOnTime: true) == Pair("All habits done", "Apps are open. Promise kept."))
        #expect(notice(habitsLeft: 0, active: false) == Pair("All habits done", "Ticked after the give-up time, so today is missed."))
        #expect(notice(habitsTotal: 0, habitsLeft: 0) == Pair("KEPT", "No habits set for today"))
        #expect(notice(onboardingDone: false) == Pair("KEPT", "Finish setup to start locking"))
        #expect(notice(breakUntil: "3:30 pm") == Pair("Lock paused", "Apps re-lock at 3:30 pm"))
    }

    @Test func aBreakOnAWeeklyLockReadsLockPausedAndNightLockdownStillComesFirst() {
        #expect(
            notice(habitsLeft: 0, weeklyLeft: 1, active: false, allDoneOnTime: true, breakUntil: "3:30 pm")
                == Pair("Lock paused", "Apps re-lock at 3:30 pm")
        )
        #expect(notice(weeklyLeft: 1, night: true) == Pair("Night lockdown", "Apps open at 7:00 am"))
    }

    // --- what Home counts, and the card under it ---

    /// A session logged today was logged in time (0 against a give-up time of 1).
    private func homeHeadline(
        _ habitsTotal: Int, _ habitsDone: Int, onTime: Bool, weeks: [WeeklyGoalRules.Week], pastDue: Bool
    ) -> Pair<String, String> {
        let loggedAt: [Int?] = weeks.filter(\.todayCounts).map { $0.doneToday ? 0 : nil }
        let day = HomeDay.of(
            habitsTotal: habitsTotal, habitsDone: habitsDone, habitsAllDoneOnTime: onTime,
            weeklyLeft: WeeklyHold.left(weeks: weeks, pastDue: pastDue),
            weeklyMissed: WeeklyHold.missed(loggedAt: loggedAt, pastDue: pastDue, dueMillis: 1)
        )
        return Pair(
            HomeCopy.headline(total: day.total, done: day.done, keptOnTime: day.keptOnTime),
            HomeCopy.line(
                total: day.total, done: day.done, giveUp: "9:00 pm", pastDue: pastDue, breakActive: false, weeklyMissed: day.weeklyMissed
            )
        )
    }

    @Test func homeDoesNotSayPromiseKeptWhileAMustDoSessionIsLeft() {
        let w = week(4, wednesday)
        let home = homeHeadline(2, 2, onTime: true, weeks: [w], pastDue: false)
        let (headline, line) = (home.first, home.second)
        #expect(headline == "One to go.")
        #expect(line == "Apps unlock when you finish, or at 9:00\u{00A0}pm.")
        #expect(WeeklyCard.of(activity: "Exercise", week: w).statusLine == "Today counts: apps lock until it's done")
    }

    @Test func homeCountsHabitsAndMustDoSessionsTogether() {
        let w = week(4, wednesday)
        #expect(homeHeadline(2, 1, onTime: false, weeks: [w], pastDue: false).first == "Two to go.")
        #expect(homeHeadline(2, 1, onTime: false, weeks: [w, w], pastDue: false).first == "Three to go.")
        #expect(
            HomeDay.of(habitsTotal: 2, habitsDone: 2, habitsAllDoneOnTime: true, weeklyLeft: 1) == HomeDay(total: 3, done: 2, keptOnTime: false)
        )
    }

    @Test func onceTheSessionIsLoggedHomeIsBackToTheHabitsAlone() {
        let w = week(4, wednesday, wednesday)
        #expect(
            homeHeadline(2, 2, onTime: true, weeks: [w], pastDue: false) == Pair("Promise kept.", "Apps are open. See you tomorrow.")
        )
        #expect(
            HomeDay.of(habitsTotal: 2, habitsDone: 2, habitsAllDoneOnTime: true, weeklyLeft: WeeklyHold.left(weeks: [w], pastDue: false))
                == HomeDay(total: 2, done: 2, keptOnTime: true)
        )
    }

    @Test func aGoalThatIsNotMustDoChangesNothingOnHome() {
        let w = week(4, sunday.plusDays(1), sunday)
        #expect(WeeklyHold.left(weeks: [w], pastDue: false) == 0)
        #expect(homeHeadline(1, 1, onTime: true, weeks: [w], pastDue: false).first == "Promise kept.")
    }

    @Test func afterTheGiveUpTimeTheCardAndTheHeadlineAgreeThatAppsAreOpenAndTheDayIsMissed() {
        let w = week(4, wednesday)
        let home = homeHeadline(2, 2, onTime: true, weeks: [w], pastDue: true)
        let (headline, line) = (home.first, home.second)
        // The session was part of today's promise (story #176): habits in time are not enough.
        #expect(headline == "Too late to count.")
        #expect(line == "Apps are open. Today won't count.")
        #expect(
            homeHeadline(2, 2, onTime: true, weeks: [week(4, wednesday, wednesday)], pastDue: true)
                == Pair("Promise kept.", "Apps are open. See you tomorrow."),
            "with the session logged in time"
        )
        let card = WeeklyCard.of(activity: "Exercise", week: w, lockEndedToday: true)
        #expect(card.status == .lockEnded)
        #expect(card.statusLine == "Past the give-up time, no lock")
        #expect(!card.statusLine.contains("apps lock"), "no line promises a lock once it has ended")
        // Habits left as well: Home's own "today won't count" line, and the same card line.
        #expect(
            homeHeadline(2, 1, onTime: false, weeks: [w], pastDue: true) == Pair("One to go.", "Apps are open. Today won't count.")
        )
    }

    @Test func theGiveUpTimeChangesNothingForACardThatIsNotMustDoOrIsLogged() {
        #expect(WeeklyCard.of(activity: "Exercise", week: week(4, sunday.plusDays(1), sunday), lockEndedToday: true).status == .onTrack)
        #expect(WeeklyCard.of(activity: "Exercise", week: week(4, wednesday, wednesday), lockEndedToday: true).status == .onTrack)
        #expect(WeeklyCard.of(activity: "Exercise", week: week(4, friday, friday), lockEndedToday: true).status == .doneToday)
        #expect(WeeklyCard.of(activity: "Exercise", week: week(4, wednesday)).status == .todayCounts)
    }

    // --- loosening a goal that holds the lock ---

    @Test func loweringOrDeletingAGoalThatHoldsTheLockAsksFirst() {
        let w = week(4, wednesday)
        let holds = WeeklyGoalLockEdit.holdsLock(dailyLockActive: true, week: w)
        #expect(holds)
        #expect(WeeklyGoalLockEdit.confirm(holdsLock: holds, savedDays: 4, newDays: 2) == WeeklyGoalLockEdit.lowerWhileLocked)
        #expect(WeeklyGoalLockEdit.confirm(holdsLock: holds, savedDays: 4, newDays: 3) == WeeklyGoalLockEdit.lowerWhileLocked)
        #expect(WeeklyGoalLockEdit.confirm(holdsLock: holds, savedDays: 4, newDays: nil) == WeeklyGoalLockEdit.deleteWhileLocked)
        #expect(WeeklyGoalLockEdit.lowerWhileLocked.hasPrefix("Your apps are locked right now."))
        #expect(WeeklyGoalLockEdit.deleteWhileLocked.hasPrefix("Your apps are locked right now."))
    }

    @Test func raisingItOrOnlyRenamingItAsksNothing() {
        #expect(WeeklyGoalLockEdit.confirm(holdsLock: true, savedDays: 4, newDays: 5) == nil)
        #expect(WeeklyGoalLockEdit.confirm(holdsLock: true, savedDays: 4, newDays: 4) == nil)
    }

    @Test func aGoalThatDoesNotHoldTheLockAsksNothing() {
        let w = week(4, wednesday)
        #expect(
            !WeeklyGoalLockEdit.holdsLock(dailyLockActive: false, week: w), "outside the window, on a break or past the give-up time"
        )
        #expect(
            !WeeklyGoalLockEdit.holdsLock(dailyLockActive: true, week: week(4, sunday.plusDays(1), sunday)),
            "habits hold the lock, this goal does not"
        )
        #expect(!WeeklyGoalLockEdit.holdsLock(dailyLockActive: true, week: week(4, wednesday, wednesday)), "its session is logged")
        #expect(WeeklyGoalLockEdit.confirm(holdsLock: false, savedDays: 4, newDays: 2) == nil)
        #expect(WeeklyGoalLockEdit.confirm(holdsLock: false, savedDays: 4, newDays: nil) == nil)
    }
}
