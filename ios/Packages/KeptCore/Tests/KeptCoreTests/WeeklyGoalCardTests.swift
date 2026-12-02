import Testing
@testable import KeptCore

/// Port of `WeeklyGoalCardTest.kt`. Home's weekly card (issue #165, Home; story #174): what it says
/// for a goal's week.
struct WeeklyGoalCardTests {
    private typealias DayState = WeeklyGoalRules.DayState

    // The week of Sunday 22 to Saturday 28 November 2026.
    private let sun = LocalDate.of(2026, 11, 22)
    private func day(_ n: Int) -> LocalDate { sun.plusDays(n) }
    private let longAgo = LocalDate.of(2026, 11, 1)

    private func card(
        _ target: Int, _ today: LocalDate, _ sessions: LocalDate..., from: LocalDate? = nil, activity: String = "Exercise",
        goalTarget: String? = nil
    ) -> WeeklyCard {
        WeeklyCard.of(
            activity: activity,
            week: WeeklyGoalRules.week(
                goal: WeeklyGoalRules.Goal(daysPerWeek: target, effectiveFrom: from ?? longAgo), sessionDates: Set(sessions), today: today
            ),
            goalTarget: goalTarget
        )
    }

    private func plainTitle(_ card: WeeklyCard) -> String { card.title.plain(WeeklyCardCopy.nbsp) }
    private func states(_ card: WeeklyCard) -> [WeeklyGoalRules.DayState] { card.days.map(\.state) }

    @Test func exampleBOneSessionOnSundayAndTheClockOnMonday() {
        let c = card(4, day(1), day(0))
        #expect(plainTitle(c) == "Exercise · 1 of 4 this week")
        #expect(states(c) == [.done, .today, .comingUp, .comingUp, .comingUp, .comingUp, .comingUp])
        #expect(c.status == .onTrack)
        #expect(c.statusLine == "On track, no lock")
        #expect(c.segments == 4)
        #expect(c.filled == 1)
        #expect(!c.doneToday)
    }

    @Test func exampleANothingLoggedAndTheClockOnWednesday() {
        let c = card(4, day(3))
        #expect(plainTitle(c) == "Exercise · 0 of 4 this week")
        #expect(states(c) == [.skipped, .skipped, .skipped, .today, .comingUp, .comingUp, .comingUp])
        #expect(c.status == .todayCounts)
        #expect(c.statusLine == "Today counts: apps lock until it's done")
        #expect(c.filled == 0)
    }

    @Test func markingTodayDoneMovesTheCountAndTodaysCellAndUndoMovesThemBack() {
        let after = card(4, day(1), day(0), day(1))
        #expect(plainTitle(after) == "Exercise · 2 of 4 this week")
        #expect(after.days[1].state == .done)
        #expect(after.days[1].isToday)
        #expect(after.doneToday)
        #expect(after.filled == 2)
        // Undo takes today's session away again: the count, today's cell and the bar go back.
        let undone = card(4, day(1), day(0))
        #expect(plainTitle(undone) == "Exercise · 1 of 4 this week")
        #expect(undone.days[1].state == .today)
        #expect(!undone.doneToday)
        #expect(undone.filled == 1)
    }

    @Test func aMustDoDayStopsCountingOnceTodaysSessionIsLogged() {
        let c = card(4, day(3), day(3))
        #expect(plainTitle(c) == "Exercise · 1 of 4 this week")
        #expect(c.status == .onTrack)
    }

    @Test func theNextSundayReads0Of4WithAnEmptyStrip() {
        let c = card(4, day(7), day(0), day(2), day(3), day(5))
        #expect(plainTitle(c) == "Exercise · 0 of 4 this week")
        #expect(states(c) == [DayState.today] + Array(repeating: DayState.comingUp, count: 6))
        #expect(c.filled == 0)
        #expect(c.status == .onTrack)
    }

    @Test func aCompleteWeekIsOnTrackAndEverySegmentIsFilled() {
        let c = card(4, day(4), day(0), day(1), day(3), day(4))
        #expect(plainTitle(c) == "Exercise · 4 of 4 this week")
        #expect(c.segments == 4)
        #expect(c.filled == 4)
        #expect(c.status == .onTrack)
        #expect(c.doneToday)
    }

    @Test func moreSessionsThanTheTargetFillNoMoreSegmentsThanThereAre() {
        let c = card(2, day(3), day(0), day(1), day(3))
        #expect(plainTitle(c) == "Exercise · 3 of 2 this week")
        #expect(c.segments == 2)
        #expect(c.filled == 2)
    }

    @Test func theFirstPartialWeekShowsTheReducedTargetAndTheDaysBeforeAsNotCounted() {
        // Set on Wednesday with 4 days a week: 3 this week (Thursday to Saturday), no lock today.
        let wed = card(4, day(3), from: day(3))
        #expect(plainTitle(wed) == "Exercise · 0 of 3 this week")
        #expect(wed.segments == 3)
        #expect(states(wed) == [.notCounted, .notCounted, .notCounted, .today, .comingUp, .comingUp, .comingUp])
        #expect(wed.status == .onTrack)
        // Thursday, nothing logged: the creation day is not a skip, and today counts.
        let thu = card(4, day(4), from: day(3))
        #expect(thu.days[3].state == .notCounted)
        #expect(thu.status == .todayCounts)
    }

    @Test func aGoalSetOnSaturdayAsksForNothingThatWeek() {
        let c = card(4, day(6), from: day(6))
        #expect(plainTitle(c) == "Exercise · 0 of 0 this week")
        #expect(c.segments == 0)
        #expect(c.status == .onTrack)
    }

    @Test func aLostWeekStillSaysTodayCountsAndAfterTodaysSessionItDoesNotClaimOnTrack() {
        // Target 4, nothing until Friday: 2 days left, 4 needed.
        let fri = card(4, day(5))
        #expect(fri.status == .todayCounts)
        let done = card(4, day(5), day(5))
        #expect(done.status == .doneToday)
        #expect(done.statusLine == "Done for today, no lock")
    }

    @Test func target7CountsEveryDayUntilItIsLogged() {
        #expect(card(7, day(0)).status == .todayCounts)
        #expect(card(7, day(0), day(0)).status == .onTrack)
    }

    @Test func theStripIsLabelledSuToSa() {
        #expect(card(4, day(1)).days.map(\.label) == ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"])
    }

    @Test func everyDaysStateHasASpokenDescription() {
        let c = card(4, day(3), day(1), from: day(0))
        #expect(
            c.days.map(\.spoken) == [
                "Sunday, not counted",
                "Monday, done",
                "Tuesday, skipped",
                "Wednesday, today, not done yet",
                "Thursday, coming up",
                "Friday, coming up",
                "Saturday, coming up",
            ]
        )
        #expect(card(4, day(3), day(3)).days[3].spoken == "Wednesday, today, done")
    }

    @Test func theCountNeverWrapsApartAndALongActivityIsKeptWhole() {
        let c = card(4, day(1), day(0), activity: "Practice the double bass now")
        #expect(c.title == "Practice the double bass now · 1\(WeeklyCardCopy.nbsp)of\(WeeklyCardCopy.nbsp)4 this week")
    }

    @Test func theTodayRowAndTheSectionUseTheIssuesAndTheMockupsWords() {
        #expect(WeeklyCardCopy.section == "This week")
        #expect(WeeklyCardCopy.span == "Sun to Sat")
        #expect(WeeklyCardCopy.todayRow == "Today")
        #expect(WeeklyCardCopy.add == "Add a weekly goal")
        #expect(WeeklyCardCopy.addLine == "For things you don't need to do every day.")
    }

    @Test func theTodayRowCarriesTheGoalsTargetAndReadsTodayAloneWithoutOne() {
        #expect(card(4, day(3), goalTarget: "30\(WeeklyCardCopy.nbsp)min").todayDetail.plain(WeeklyCardCopy.nbsp) == "Today · 30 min")
        #expect(card(4, day(3)).todayDetail == "Today", "a migrated goal reads as before")
        #expect(
            card(4, day(3), goalTarget: "30 min").title.plain(WeeklyCardCopy.nbsp) == "Exercise · 0 of 4 this week",
            "the title keeps its cadence"
        )
        #expect(WeeklyCardCopy.todayRow(nil) == "Today")
    }

    // --- the first week (#218) -------------------------------------------------------------------

    private func firstWeek(_ days: Int, _ setOn: LocalDate, today: LocalDate? = nil) -> String? {
        WeeklyCard.of(
            activity: "Exercise",
            week: WeeklyGoalRules.week(
                goal: WeeklyGoalRules.Goal(daysPerWeek: days, effectiveFrom: setOn), sessionDates: [], today: today ?? setOn
            ),
            daysPerWeek: days
        ).firstWeekLine?.plain(WeeklyCardCopy.nbsp)
    }

    @Test func aGoalSetMidWeekSaysHowManyDaysAreLeftAndWhatThisWeekAsks() {
        #expect(firstWeek(4, day(3)) == "First week: 3 days left, so 3 this week")
        #expect(firstWeek(4, day(5)) == "First week: 1 day left, so 1 this week")
        #expect(firstWeek(2, day(6)) == "First week: no days left, so it starts Sunday")
        #expect(firstWeek(4, day(3), today: day(5)) == "First week: 3 days left, so 3 this week", "it stays all week")
    }

    @Test func noLineWhenTheFirstWeekAsksForEveryDayOrAfterIt() {
        #expect(firstWeek(2, day(3)) == nil)
        #expect(firstWeek(4, day(0)) == nil)
        #expect(firstWeek(4, day(3), today: day(8)) == nil)
        #expect(card(4, day(3), from: day(3)).firstWeekLine == nil, "without the goal's days there is no line")
    }
}
