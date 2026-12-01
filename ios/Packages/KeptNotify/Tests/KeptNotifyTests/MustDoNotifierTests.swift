// Port of core/notify/MustDoNotifierTest.kt.

import Foundation
import KeptCore
import KeptData
import Testing
@testable import KeptNotify

/// The must-do notification as it is really posted (issue #165, story #175): the real
/// `KeptNotifications` and `KeptPreferences`, over an in-memory store and a recording notification
/// centre where Android runs under Robolectric. "Once per goal per day" has to hold when the
/// process is restarted in the middle of the day, so a second notifier with fresh objects stands
/// in for the restart.
struct MustDoNotifierTests {
    private let database: KeptDatabase
    private let center = RecordingNotificationCenter()
    private let sunday = LocalDate.of(2026, 11, 22)
    private let wednesday = LocalDate.of(2026, 11, 22).plusDays(3)
    private let nine = LocalTime.of(9, 0)

    /// Android's `setUp` grants the permission, wipes the preferences and empties the shade; here
    /// each test starts with an empty store and an empty centre that allows notifications.
    init() throws {
        database = try .inMemory()
    }

    private var prefs: KeptPreferences { KeptPreferences(database: database) }

    /// A notifier as a newly started process builds it: nothing carried over in memory.
    private func freshNotifier() -> MustDoNotifier {
        MustDoNotifier(prefs: KeptPreferences(database: database), notifications: KeptNotifications(center: center))
    }

    private func goal(_ id: Int, _ title: String, _ days: Int, _ today: LocalDate, _ sessions: LocalDate...) -> WeeklyGoalWeek {
        WeeklyGoalWeek(
            goal: WeeklyGoalEntity(id: id, title: title, iconKey: "run", daysPerWeek: days, createdAt: 0, effectiveFrom: "2026-11-01"),
            week: WeeklyGoalRules.week(
                goal: WeeklyGoalRules.Goal(daysPerWeek: days, effectiveFrom: LocalDate.of(2026, 11, 1)), sessionDates: Set(sessions), today: today
            )
        )
    }

    /// 7:00 am to 9:00 pm, no habits left, and `goals`.
    private func state(_ goals: WeeklyGoalWeek...) -> LockState {
        LockState(
            settings: Settings(onboardingDone: true), today: TodaySummary(habits: []), breakActiveUntil: nil,
            breaksUsedThisWeek: 0, userExceptions: [], unprotectedToday: false, weekly: goals
        )
    }

    private func mustDo() -> [NotificationRequest] {
        center.delivered.map(\.request).filter { $0.identifier.hasPrefix(KeptNotifications.idMustDoBase) }
    }

    @Test func exampleAPostsItsNotificationOnceWithTheIssuesWords() async throws {
        let notifier = freshNotifier()
        let s = state(goal(1, "Exercise", 4, wednesday))
        try await notifier.check(state: s, localTime: nine)
        let n = try mustDo().single()
        #expect(n.title == "No exercise yet this week")
        #expect(n.body == "Only 4 days left and you need 4. Your apps are locked until today's session is done.")
        #expect(n.userInfo[KeptNotifications.extraChannel] == KeptNotifications.chReminder)
        #expect(try await prefs.mustDoNotified() == [1: "2026-11-25"])
        // Tick after tick, minute after minute: nothing new. Swiped away, it stays away.
        center.dismiss()
        for minute in 0..<3 { try await notifier.check(state: s, localTime: LocalTime.of(9, minute)) }
        #expect(mustDo().isEmpty)
    }

    @Test func itIsNotPostedAgainAfterTheProcessIsRestarted() async throws {
        let s = state(goal(1, "Exercise", 4, wednesday))
        try await freshNotifier().check(state: s, localTime: nine)
        #expect(mustDo().count == 1)
        center.dismiss()
        // A new process: new objects, the same stored mark.
        try await freshNotifier().check(state: s, localTime: LocalTime.of(13, 0))
        #expect(mustDo().isEmpty, "posted a second time after a restart")
    }

    @Test func itWaitsForTheLockStartAndIsNotPostedAfterTheGiveUpTime() async throws {
        let s = state(goal(1, "Exercise", 4, wednesday))
        try await freshNotifier().check(state: s, localTime: LocalTime.of(6, 59))
        #expect(mustDo().isEmpty)
        try await freshNotifier().check(state: s, localTime: LocalTime.of(21, 0))
        #expect(mustDo().isEmpty)
        try await freshNotifier().check(state: s, localTime: LocalTime.of(7, 0))
        #expect(mustDo().count == 1)
    }

    @Test func loggingTheSessionTakesItDownAndAnUndoDoesNotBringItBack() async throws {
        let notifier = freshNotifier()
        try await notifier.check(state: state(goal(1, "Exercise", 4, wednesday)), localTime: nine)
        #expect(mustDo().count == 1)
        try await notifier.check(state: state(goal(1, "Exercise", 4, wednesday, wednesday)), localTime: nine)
        #expect(mustDo().isEmpty, "still up after the session was logged")
        try await notifier.check(state: state(goal(1, "Exercise", 4, wednesday)), localTime: nine)
        #expect(mustDo().isEmpty, "posted again after an undo")
    }

    @Test func theGiveUpTimeTakesItDown() async throws {
        let notifier = freshNotifier()
        let s = state(goal(1, "Exercise", 4, wednesday))
        try await notifier.check(state: s, localTime: LocalTime.of(20, 59))
        #expect(mustDo().count == 1)
        try await notifier.check(state: s, localTime: LocalTime.of(21, 0))
        #expect(mustDo().isEmpty)
    }

    @Test func theNextMustDoDayGetsItsOwnProgressAware() async throws {
        let notifier = freshNotifier()
        try await notifier.check(state: state(goal(1, "Exercise", 4, wednesday)), localTime: nine)
        try await notifier.check(state: state(goal(1, "Exercise", 4, wednesday, wednesday)), localTime: nine)
        let thursday = wednesday.plusDays(1)
        try await notifier.check(state: state(goal(1, "Exercise", 4, thursday, wednesday)), localTime: nine)
        let n = try mustDo().single()
        #expect(n.title == "1 of 4 exercise so far this week")
        #expect(n.body == "Only 3 days left and you need 3. Your apps are locked until today's session is done.")
        #expect(try await prefs.mustDoNotified() == [1: "2026-11-26"])
    }

    @Test func twoGoalsEachGetTheirOwnNotificationOnce() async throws {
        let notifier = freshNotifier()
        let s = state(goal(1, "Exercise", 4, wednesday), goal(2, "Practice", 7, wednesday, sunday, sunday.plusDays(1), sunday.plusDays(2)))
        try await notifier.check(state: s, localTime: nine)
        #expect(Set(mustDo().map(\.title)) == ["No exercise yet this week", "3 of 7 practice so far this week"])
        #expect(try await prefs.mustDoNotified() == [1: "2026-11-25", 2: "2026-11-25"])
        // One logged: its notification goes, the other stays.
        try await notifier.check(
            state: state(goal(1, "Exercise", 4, wednesday, wednesday), goal(2, "Practice", 7, wednesday, sunday, sunday.plusDays(1), sunday.plusDays(2))),
            localTime: nine
        )
        #expect(mustDo().map(\.title) == ["3 of 7 practice so far this week"])
    }

    @Test func noNotificationOnADayThatIsNotMustDo() async throws {
        try await freshNotifier().check(state: state(goal(1, "Exercise", 4, sunday.plusDays(1), sunday)), localTime: nine)
        #expect(mustDo().isEmpty)
        #expect(try await prefs.mustDoNotified().isEmpty)
    }

    @Test func withNotificationsNotAllowedNothingIsMarkedSoAllowingThemLaterStillPostsTodays() async throws {
        center.authorization = .denied
        let s = state(goal(1, "Exercise", 4, wednesday))
        try await freshNotifier().check(state: s, localTime: nine)
        #expect(try await prefs.mustDoNotified().isEmpty)
        center.authorization = .authorized
        try await freshNotifier().check(state: s, localTime: LocalTime.of(10, 0))
        #expect(mustDo().count == 1)
    }

    // --- "All habits done. Apps are open." must not be posted while a session holds the lock ---

    private struct NothingInFront: ForegroundSignal {
        let isForeground = false
    }

    private func dayCompletion(_ day: String, _ hhmm: String) -> NotificationDayCompletion {
        let time = TimeSource.fixed(at(day, hhmm), zone: .gmt)
        return NotificationDayCompletion(
            notifications: KeptNotifications(center: center),
            foreground: NothingInFront(),
            weeklyGoals: WeeklyGoalRepository(goalDao: database.weeklyGoalDao(), entryDao: database.weeklyGoalEntryDao(), time: time),
            prefs: KeptPreferences(database: database),
            time: time
        )
    }

    private func dayDone() -> Bool {
        center.delivered.contains { $0.request.identifier == KeptNotifications.idDayDone }
    }

    @Test func theHabitsFinishedFromTheShadeOnAMustDoDayDoNotAnnounceOpenApps() async throws {
        _ = try await database.weeklyGoalDao().insert(WeeklyGoalEntity(title: "Exercise", iconKey: "run", daysPerWeek: 4, createdAt: 0, effectiveFrom: "2026-11-01"))
        try await dayCompletion("2026-11-25", "09:00").onDayCompleted()
        #expect(!dayDone(), "\"Apps are open\" was posted while the weekly session holds the lock")
    }

    @Test func withNoMustDoSessionLeftItIsAnnouncedAsBefore() async throws {
        _ = try await database.weeklyGoalDao().insert(WeeklyGoalEntity(title: "Exercise", iconKey: "run", daysPerWeek: 4, createdAt: 0, effectiveFrom: "2026-11-01"))
        // Monday: 6 days for 4, not a must-do day.
        try await dayCompletion("2026-11-23", "09:00").onDayCompleted()
        #expect(dayDone())
    }
}
