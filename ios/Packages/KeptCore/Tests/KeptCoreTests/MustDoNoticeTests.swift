import Testing
@testable import KeptCore

/// Port of `MustDoNoticeTest.kt`. When the must-do notification is posted and taken down (issue
/// #165, The mechanic; story #175): once per goal per day, at the lock start or as soon as the
/// state appears later in the window. The stored mark (goal id to date) is an input, so "once"
/// holds across a restart of the process.
struct MustDoNoticeTests {
    private let sunday = LocalDate.of(2026, 11, 22)
    private var wednesday: LocalDate { sunday.plusDays(3) }
    private let longAgo = LocalDate.of(2026, 11, 1)

    private func goal(
        _ id: Int, _ target: Int, _ today: LocalDate, _ done: LocalDate..., activity: String = "Exercise", from: LocalDate? = nil
    ) -> MustDoNotice.Goal {
        MustDoNotice.Goal(
            id: id,
            activity: activity,
            week: WeeklyGoalRules.week(
                goal: WeeklyGoalRules.Goal(daysPerWeek: target, effectiveFrom: from ?? longAgo), sessionDates: Set(done), today: today
            )
        )
    }

    private func decide(
        _ goals: [MustDoNotice.Goal],
        windowActive: Bool = true,
        notified: [Int: String] = [:],
        showing: Set<Int> = [],
        onboardingDone: Bool = true
    ) -> MustDoNotice.Decision {
        MustDoNotice.decide(onboardingDone: onboardingDone, windowActive: windowActive, goals: goals, notified: notified, showing: showing)
    }

    @Test func atTheLockStartOnAMustDoDayItPostsExampleAsWords() {
        let d = decide([goal(1, 4, wednesday)])
        #expect(
            d.post == [
                MustDoNotice.Post(
                    goalId: 1, date: "2026-11-25", title: "No exercise yet this week",
                    body: "Only 4 days left and you need 4. Your apps are locked until today's session is done."
                ),
            ]
        )
        #expect(d.clear.isEmpty)
    }

    @Test func itWaitsForTheLockWindowToOpen() {
        #expect(decide([goal(1, 4, wednesday)], windowActive: false).nothing)
    }

    @Test func oncePostedItIsNotPostedAgainThatDay() {
        let d = decide([goal(1, 4, wednesday)], notified: [1: "2026-11-25"], showing: [1])
        #expect(d.nothing)
    }

    @Test func theMarkOutlivesTheProcessAFreshStartWithItStoredPostsNothing() {
        // Nothing in memory, the notification swiped away, only the stored mark is left.
        #expect(decide([goal(1, 4, wednesday)], notified: [1: "2026-11-25"], showing: []).nothing)
    }

    @Test func yesterdaysMarkDoesNotHoldBackTodays() throws {
        let thursday = wednesday.plusDays(1)
        let d = decide([goal(1, 4, thursday)], notified: [1: "2026-11-25"])
        #expect(try d.post.single().date == "2026-11-26")
        #expect(try d.post.single().title == "No exercise yet this week")
    }

    @Test func noNotificationOnADayThatIsNotMustDo() {
        // Example B, Monday; example D, Friday; the Sunday after example C.
        #expect(decide([goal(1, 4, sunday.plusDays(1), sunday)]).nothing)
        #expect(
            decide([goal(1, 4, sunday.plusDays(5), sunday, sunday.plusDays(1), sunday.plusDays(2), sunday.plusDays(4))]).nothing
        )
        #expect(decide([goal(1, 4, sunday.plusDays(7), wednesday)]).nothing)
    }

    @Test func noNotificationOnTheDayTheGoalIsSet() {
        #expect(decide([goal(1, 7, wednesday, from: wednesday)]).nothing)
    }

    @Test func noNotificationOnceTheSessionIsLoggedAndOneAlreadyUpComesDown() {
        let logged = [goal(1, 4, wednesday, wednesday)]
        #expect(decide(logged).nothing)
        let d = decide(logged, notified: [1: "2026-11-25"], showing: [1])
        #expect(d.post.isEmpty)
        #expect(d.clear == [1])
    }

    @Test func anUndoAfterTheNotificationDoesNotPostASecondOneThatDay() {
        // Posted, logged (cleared), undone: must-do again with today's mark stored.
        #expect(decide([goal(1, 4, wednesday)], notified: [1: "2026-11-25"]).nothing)
    }

    @Test func theStateAppearingLaterInTheWindowPostsRightAway() {
        // 2 a week at noon: nothing. Raised to 4: today is must-do now.
        #expect(decide([goal(1, 2, wednesday)]).nothing)
        #expect(decide([goal(1, 4, wednesday)]).post.count == 1)
    }

    @Test func theGiveUpTimeTakesItDownAndNothingIsPostedAfterIt() {
        let d = decide([goal(1, 4, wednesday)], windowActive: false, notified: [1: "2026-11-25"], showing: [1])
        #expect(d.post.isEmpty)
        #expect(d.clear == [1])
        // The state first appearing after the give-up time: the lock is over for today.
        #expect(decide([goal(1, 4, wednesday)], windowActive: false).nothing)
    }

    @Test func aGoalRemovedOrLoweredWhileItsNotificationIsUpTakesItDown() {
        #expect(decide([], notified: [1: "2026-11-25"], showing: [1]).clear == [1])
        #expect(decide([goal(1, 2, wednesday)], notified: [1: "2026-11-25"], showing: [1]).clear == [1])
    }

    @Test func eachGoalGetsItsOwnOnce() throws {
        let goals = [
            goal(1, 4, wednesday),
            goal(2, 7, wednesday, sunday, sunday.plusDays(1), sunday.plusDays(2), activity: "Practice"),
            goal(3, 2, wednesday, activity: "Read"),
        ]
        let d = decide(goals, notified: [1: "2026-11-25"], showing: [1])
        #expect(d.post.map(\.goalId) == [2])
        #expect(try d.post.single().title == "3 of 7 practice so far this week")
        #expect(d.clear.isEmpty)
    }

    @Test func nothingIsPostedBeforeOnboardingIsDone() {
        #expect(decide([goal(1, 4, wednesday)], onboardingDone: false).nothing)
    }
}
