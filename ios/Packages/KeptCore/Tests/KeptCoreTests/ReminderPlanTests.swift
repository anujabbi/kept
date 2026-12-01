import Testing
@testable import KeptCore

/// Port of `ReminderPlanTest.kt`. When a reminder is worth showing, and when one already on screen
/// has to come down (issue #9). This is the branching the Android `ReminderPoster` used to hold
/// inline, where it needed a DataStore, a database and a notification manager to reach.
struct ReminderPlanTests {
    private let twoHabits = [ReminderPlan.Habit(id: 1, title: "Exercise"), ReminderPlan.Habit(id: 2, title: "Read")]

    private func decide(
        kind: ReminderKind = .lastCall,
        onboardingDone: Bool = true,
        remindersEnabled: Bool = true,
        remaining: [ReminderPlan.Habit]? = nil,
        totalHabits: Int = 2,
        minutesLeft: Int = 30,
        streakDays: Int = 4,
        dueMinute: Int = 21 * 60
    ) -> ReminderPlan.Decision {
        ReminderPlan.decide(
            kind: kind, onboardingDone: onboardingDone, remindersEnabled: remindersEnabled, remaining: remaining ?? twoHabits,
            totalHabits: totalHabits, minutesLeft: minutesLeft, streakDays: streakDays, dueMinute: dueMinute
        )
    }

    /// The associated values of `ReminderPlan.Decision.post`, as the Kotlin `Post` class holds them.
    private struct Post {
        var title: String
        var body: String
        var actions: [ReminderPlan.Action]
        var openApp: Bool
    }

    /// Kotlin's `decide(...) as ReminderPlan.Decision.Post`.
    private func post(_ decision: ReminderPlan.Decision) throws -> Post {
        guard case let .post(title, body, actions, openApp) = decision else {
            throw UnexpectedCase(decision, expected: "ReminderPlan.Decision.post")
        }
        return Post(title: title, body: body, actions: actions, openApp: openApp)
    }

    @Test func aLiveRungIsPostedWithCopyAndAButtonPerHabit() throws {
        let d = try post(decide())
        #expect(d.title == "30 minutes left. 4-day streak on the line.")
        #expect(d.body == "2 habits to go. Apps stay locked until then.")
        #expect(
            d.actions == [ReminderPlan.Action(habitId: 1, label: "Done: Exercise"), ReminderPlan.Action(habitId: 2, label: "Done: Read")]
        )
        #expect(!d.openApp)
    }

    @Test func oneHabitGetsAnUnnamedButton() throws {
        let d = try post(decide(remaining: [ReminderPlan.Habit(id: 9, title: "Read")], totalHabits: 1))
        #expect(d.actions == [ReminderPlan.Action(habitId: 9, label: "Mark done")])
    }

    @Test func aFourthHabitSpendsTheLastSlotOnOpenKEPT() throws {
        let four = (1...4).map { ReminderPlan.Habit(id: $0, title: "H\($0)") }
        let d = try post(decide(remaining: four, totalHabits: 4))
        #expect(d.actions.map(\.habitId) == [1, 2])
        #expect(d.openApp)
    }

    @Test func aPhotoHabitGetsOpenKEPTRatherThanAMarkDoneItCannotHonour() throws {
        // "Mark done" on a photo habit would complete it with no photo at all, from the shade:
        // an easier path than the app offers, and the opposite of what the proof is for (issue #9).
        let d = try post(
            decide(
                remaining: [ReminderPlan.Habit(id: 1, title: "Tidy room", proof: .photo)],
                totalHabits: 1
            )
        )
        #expect(d.actions == [])
        #expect(d.openApp)
    }

    @Test func aMixedDayKeepsButtonsForTheManualHabitsAndAddsOpenKEPT() throws {
        let d = try post(
            decide(
                remaining: [
                    ReminderPlan.Habit(id: 1, title: "Exercise"),
                    ReminderPlan.Habit(id: 2, title: "Tidy room", proof: .photo),
                ],
                totalHabits: 2
            )
        )
        #expect(d.actions.map(\.habitId) == [1])
        #expect(d.openApp)
        // Two habits remain, so the one button still names its habit.
        #expect(try d.actions.single().label == "Done: Exercise")
    }

    @Test func aPhotoHabitCostsAButtonSlotNeverOpenKEPT() throws {
        // Three manual habits would fill all three slots; with a photo habit outstanding, only two
        // fit, because "Open KEPT" is the only way to finish the day.
        let d = try post(
            decide(
                remaining: [
                    ReminderPlan.Habit(id: 1, title: "A"),
                    ReminderPlan.Habit(id: 2, title: "B"),
                    ReminderPlan.Habit(id: 3, title: "C"),
                    ReminderPlan.Habit(id: 4, title: "Photo", proof: .photo),
                ],
                totalHabits: 4
            )
        )
        #expect(d.actions.map(\.habitId) == [1, 2])
        #expect(d.openApp)
    }

    @Test func threeManualHabitsStillFillEverySlot() throws {
        let d = try post(
            decide(
                remaining: (1...3).map { ReminderPlan.Habit(id: $0, title: "H\($0)") },
                totalHabits: 3
            )
        )
        #expect(d.actions.map(\.habitId) == [1, 2, 3])
        #expect(!d.openApp)
    }

    @Test func remindersSwitchedOffSkipAndTakeDownWhatIsOnScreen() {
        #expect(decide(remindersEnabled: false) == .skip(clearExisting: true))
    }

    @Test func aDayAlreadyFinishedSkipsAndTakesDownWhatIsOnScreen() {
        #expect(decide(remaining: []) == .skip(clearExisting: true))
    }

    @Test func noHabitsAtAllSkipsAndTakesDownWhatIsOnScreen() {
        #expect(decide(remaining: [], totalHabits: 0) == .skip(clearExisting: true))
    }

    @Test func pastTheGiveUpTimeThereIsNoTimeLeftToNudgeAbout() {
        #expect(decide(minutesLeft: 0) == .skip(clearExisting: true))
        #expect(decide(minutesLeft: -5) == .skip(clearExisting: true))
    }

    @Test func beforeOnboardingThereIsNothingToSkipAndNothingToClear() {
        #expect(decide(onboardingDone: false) == .skip(clearExisting: false))
    }

    @Test func theMorningRungCountsThingsRatherThanMinutes() throws {
        let d = try post(decide(kind: .morning, minutesLeft: 840))
        #expect(d.title == "2 things today")
        #expect(d.body == "Apps lock until they're done. You have until 9:00 pm.")
    }
}
