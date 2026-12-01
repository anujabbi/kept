import Testing
@testable import KeptCore

/// Port of `PromiseRulesTest.kt`. The promise's rules that no screen test reaches cheaply (#218):
/// saved habits and goals with values the lists lack, singular units, the limits' lines, and what a
/// promise saves.
struct PromiseRulesTests {
    private func plain(_ s: String) -> String { s.plain(PromiseCopy.nbsp) }

    @Test func aSavedAmountTheListLacksIsOfferedInItsPlace() {
        #expect(PromiseRules.amounts(unit: HabitDraft.min, current: 25) == [5, 10, 15, 20, 25, 30, 45, 60, 90])
        #expect(PromiseRules.amounts(unit: HabitDraft.pages, current: 12) == [5, 10, 12, 20, 30, 50])
        #expect(PromiseRules.amounts(unit: HabitDraft.glasses, current: 12) == Array(1...10) + [12])
        #expect(PromiseRules.amounts(unit: HabitDraft.pages, current: 10) == [5, 10, 20, 30, 50])
    }

    @Test func oneOfAUnitReadsSingular() {
        #expect(plain(PromiseDraft(activity: "Drink", target: 1, unit: HabitDraft.glasses).sentence) == "I will drink 1 glass, every day.")
        #expect(plain(PromiseDraft(activity: "Stretch", target: 1, unit: HabitDraft.times).sentence) == "I will stretch 1 time, every day.")
        #expect(
            plain(PromiseDraft(activity: "Read", target: 1, unit: HabitDraft.pages, days: 1).sentence) == "I will read 1 page, 1 day a week."
        )
    }

    @Test func aPhotoPromiseHasNoAmountOrUnitAndNoTargetAsAGoal() throws {
        let d = PromiseDraft(activity: "", days: 2).pick(try #require(PromiseRules.presets.last))
        #expect(plain(d.sentence) == "I will tidy room, 2 days a week.")
        #expect(d.goalTarget == nil)
        #expect(d.goalUnit == nil)
        #expect(d.habit().proof == .photo)
        #expect(
            plain(d.somethingElse().sentence) == "I will something for 20 minutes, 2 days a week.",
            "something else drops the photo and starts at 20 minutes"
        )
    }

    @Test func aSavedHabitOpensFilledInAndAOneTapHabitReadsAs1Time() {
        #expect(
            PromiseRules.ofHabit(title: "Read", proof: .manual, target: 12, unit: HabitDraft.pages)
                == PromiseDraft(activity: "Read", target: 12, unit: HabitDraft.pages)
        )
        #expect(
            PromiseRules.ofHabit(title: "Journal", proof: .manual, target: 1, unit: HabitDraft.checkIn)
                == PromiseDraft(activity: "Journal", target: 1, unit: HabitDraft.times, custom: true)
        )
        let photo = PromiseRules.ofHabit(title: "Tidy room", proof: .photo, target: 1, unit: "photo")
        #expect(photo.photo)
        #expect(!photo.custom)
    }

    @Test func aSavedGoalOpensFilledInAndOneWithNoTargetGetsItsPresetsOr20Minutes() {
        #expect(
            PromiseRules.ofGoal(title: "Exercise", days: 4, target: 30, unit: HabitDraft.min)
                == PromiseDraft(activity: "Exercise", target: 30, unit: HabitDraft.min, days: 4)
        )
        #expect(
            PromiseRules.ofGoal(title: "Exercise", days: 4, target: nil, unit: nil)
                == PromiseDraft(activity: "Exercise", target: 30, unit: HabitDraft.min, days: 4)
        )
        #expect(
            PromiseRules.ofGoal(title: "Swim", days: 2, target: nil, unit: nil)
                == PromiseDraft(activity: "Swim", target: 20, unit: HabitDraft.min, days: 2, custom: true)
        )
        #expect(PromiseRules.ofGoal(title: "Tidy room", days: 2, target: nil, unit: nil).photo, "Tidy room with no target is the photo goal")
        #expect(PromiseRules.ofGoal(title: "Read", days: 2, target: 5000, unit: HabitDraft.pages).target == HabitDraft.maxTarget)
    }

    @Test func aGoalSavedAt7DaysAWeekKeeps7OnItsList() {
        #expect(PromiseRules.dayChoices(7) == [nil, 7, 6, 5, 4, 3, 2, 1])
        #expect(PromiseRules.dayChoices(4) == [nil, 6, 5, 4, 3, 2, 1])
    }

    @Test func aNewPromiseStartsOnTheFirstActivityNotKeptYet() {
        #expect(PromiseRules.fresh(taken: [String](), days: nil).name == "Exercise")
        #expect(PromiseRules.fresh(taken: ["exercise", "Read"], days: nil).name == "Practice")
        let none = PromiseRules.fresh(taken: PromiseRules.presets.map(\.title), days: 3)
        #expect(none.custom)
        #expect(none.activity == "")
        #expect(none.days == 3)
    }

    @Test func theLimitsSayWhatIsOffAndWhyAndANewPromiseMovesToWhatIsOn() {
        #expect(PromiseLimits.new(daily: 2, weekly: 2) == PromiseLimits(everyDay: true, weekly: true, line: nil))
        #expect(PromiseLimits.new(daily: 2, weekly: 3) == PromiseLimits(everyDay: true, weekly: false, line: WeeklyGoalCopy.limitReached))
        #expect(PromiseLimits.new(daily: 10, weekly: 0) == PromiseLimits(everyDay: false, weekly: true, line: HabitLimits.limitReached))
        #expect(PromiseLimits.new(daily: 10, weekly: 0).fit(PromiseDraft(activity: "Read", days: nil)).days == 3)
        #expect(PromiseLimits.new(daily: 2, weekly: 3).fit(PromiseDraft(activity: "Read", days: 4)).days == nil)
    }

    @Test func aSavedPromiseMaySwitchKindWithinTheLimitsAndTheLastEveryDayHabitMayNot236() {
        #expect(PromiseLimits.savedHabit(daily: 4, weekly: 2) == PromiseLimits(everyDay: true, weekly: true, line: nil))
        #expect(
            PromiseLimits.savedHabit(daily: 4, weekly: 3) == PromiseLimits(everyDay: true, weekly: false, line: WeeklyGoalCopy.limitReached)
        )
        #expect(
            PromiseLimits.savedHabit(daily: 1, weekly: 0) == PromiseLimits(everyDay: true, weekly: false, line: PromiseCopy.keepOneDaily)
        )
        #expect(PromiseLimits.savedGoal(9) == PromiseLimits(everyDay: true, weekly: true, line: nil))
        #expect(PromiseLimits.savedGoal(10) == PromiseLimits(everyDay: false, weekly: true, line: HabitLimits.limitReached))
    }

    @Test func theActivityIsTrimmedAndStopsAt28Characters() {
        #expect(PromiseDraft(activity: "").withActivity(String(repeating: "x", count: 40)).activity.utf16.count == 28)
        #expect(PromiseDraft(activity: "  Swim ").name == "Swim")
        #expect(!PromiseDraft(activity: "   ").canSave)
    }

    @Test func aNewUnitStartsAtItsOwnValue() {
        #expect(PromiseDraft(activity: "Drink", target: 30, unit: HabitDraft.min).withUnit(HabitDraft.glasses).target == 8)
        #expect(PromiseDraft(activity: "Drink", target: 30, unit: HabitDraft.min).withUnit(HabitDraft.min).target == 30)
    }
}
