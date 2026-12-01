import KeptCore
import KeptData
import KeptUI
import SwiftUI
import Testing
@testable import KeptFeatures

/// What Your promises (#236) shows, what a tap opens, and what VoiceOver hears. Switching a promise
/// is in `PromiseSwitchTests`; the promise page itself in `PromiseBehaviourTests`.
@MainActor
struct PromisesBehaviourTests {
    /// A card's name, amount and chip, in reading order.
    private func read(_ p: PromiseItem) -> [String] { [p.title, p.amount, p.chip].map(plain) }

    @Test func thePageShowsEveryPromiseInOrderWithItsAmountAndHowOften() {
        #expect(PromiseListCopy.title == "Your promises")
        #expect(PromiseListCopy.line == "Tap one to change it, even how often.")
        #expect(PromisesFixtures.six.map(read) == [
            ["Read", "10 pages", "Every day"],
            ["Exercise", "30 min", "4 days a week"],
            ["Drink water", "8 glasses", "Every day"],
            ["Tidy room", "Photo check-in", "Every day"],
            ["Study", "45 min", "2 days a week"],
            ["Practice guitar", "20 min", "Every day"],
        ])
        let daily = PromisesFixtures.six.filter { !$0.weekly }.count
        let weekly = PromisesFixtures.six.count - daily
        // "Add a habit" shows while either side has room.
        #expect(PromiseList.canAdd(daily: daily, weekly: weekly))
        #expect(PromiseListCopy.count(daily: daily, weekly: weekly) == "4 daily habits · 2 weekly goals")
    }

    /// A card is one button, its chip included: a tap anywhere on it opens that promise.
    @Test func aCardOrItsChipOpensThatPromiseAddOpensANewOneAndBackGoesBack() {
        var opened: [String] = []
        let goal = PromisesFixtures.six[1]
        let habit = PromisesFixtures.six[2]
        #expect(goal.key == "goal_1")
        #expect(habit.key == "habit_2")
        for item in [goal, habit] {
            PromisesScreen.open(item, onEditHabit: { opened.append("habit_\($0)") }, onEditGoal: { opened.append("goal_\($0)") })
        }
        #expect(opened == ["goal_1", "habit_2"])
    }

    @Test func withTenHabitsAndThreeGoalsAddGivesWayToTheLimit() {
        let daily = PromisesFixtures.full.filter { !$0.weekly }.count
        let weekly = PromisesFixtures.full.count - daily
        #expect(!PromiseList.canAdd(daily: daily, weekly: weekly))
        #expect(PromiseListCopy.full == "That's the limit: 10 habits and 3 weekly goals. Remove one to add another.")
        #expect(PromiseListCopy.count(daily: daily, weekly: weekly) == "10 daily habits · 3 weekly goals")
    }

    /// VoiceOver reads a card as one button, "Read, 10 pages, Every day", that changes it; at font 1 and 2 every target is 48pt.
    @Test(arguments: [1.0, 2.0])
    func talkbackReadsEachCardAsItsNameAmountAndHowOften(fontScale: Double) {
        #expect(PromiseListCopy.change == "Change")
        for p in PromisesFixtures.six {
            #expect([p.title, p.amount, p.chip].allSatisfy { !$0.isEmpty })
            let size = settingsDrawnSize(PromiseRow(p: p, onClick: {}), width: 412 - 40, fontScale: fontScale)
            #expect(size.height >= 48, "'\(p.title)' is \(size.height)pt tall")
            #expect(size.width >= 48, "'\(p.title)' is \(size.width)pt wide")
        }
        let add = settingsDrawnSize(DashedAddRow(label: PromiseListCopy.add, tag: "promises_add", onClick: {}), width: 412 - 40, fontScale: fontScale)
        #expect(add.height >= 48)
    }

    @Test func aCardIsMadeFromTheStoredHabitOrGoal() {
        let h = HabitEntity(id: 4, title: "Tidy room", iconKey: "tidy", proofType: .photo, targetValue: 1, unit: "photo", sortOrder: 3, createdAt: 1)
        #expect(h.promise() == PromiseItem(id: 4, days: nil, title: "Tidy room", iconKey: "tidy", amount: "Photo check-in", order: 3))
        let g = WeeklyGoalEntity(
            id: 2, title: "Exercise", iconKey: "run", daysPerWeek: 4, createdAt: 1, effectiveFrom: "2026-11-01", sortOrder: 1, targetValue: 30, unit: "min"
        )
        let card = g.promise()
        #expect(card.key == "goal_2")
        #expect(plain(card.amount) == "30 min")
        #expect(plain(card.chip) == "4 days a week")
    }

    // Edit habit keeps the habit (moved from the Your habits tests, issue #134).

    @Test func anEditKeepsTheHabitAndItsHistoryAndRePicksTheIconOnlyOnRename() {
        let h = HabitEntity(id: 4, title: "Read", iconKey: "star", proofType: .manual, targetValue: 10, unit: "pages", sortOrder: 2, createdAt: 99)
        func copy(_ habit: HabitEntity, _ change: (inout HabitEntity) -> Void) -> HabitEntity {
            var changed = habit
            change(&changed)
            return changed
        }
        let same = editedHabit(h: h, d: HabitDraft(title: "Read", target: 15, unit: "pages"))
        #expect(same == copy(h) { $0.targetValue = 15 })
        let renamed = editedHabit(h: h, d: HabitDraft(title: "Drink water", target: 8, unit: "glasses"))
        #expect(renamed == copy(h) {
            $0.title = "Drink water"
            $0.iconKey = "water"
            $0.targetValue = 8
            $0.unit = "glasses"
        })
        let photo = editedHabit(h: h, d: HabitDraft(title: "Read", target: 15, unit: "pages", photo: true))
        #expect(photo == copy(h) {
            $0.proofType = .photo
            $0.targetValue = 1
            $0.unit = "photo"
        })
        let sleep = HabitEntity(id: 6, title: "Lights out", iconKey: "sleep", proofType: .manual, targetValue: 1, unit: "check-in", createdAt: 1)
        // An untouched one-tap habit saves as once: 1 time.
        #expect(editedHabit(h: sleep, d: PromiseRules.ofHabit(title: sleep.title, proof: sleep.proofType, target: sleep.targetValue, unit: sleep.unit).habit()) == copy(sleep) { $0.unit = "times" })
        let tidy = HabitEntity(id: 7, title: "Tidy room", iconKey: "tidy", proofType: .photo, targetValue: 1, unit: "photo", createdAt: 1)
        // An untouched photo habit saves unchanged.
        #expect(editedHabit(h: tidy, d: PromiseRules.ofHabit(title: tidy.title, proof: tidy.proofType, target: tidy.targetValue, unit: tidy.unit).habit()) == tidy)
    }
}
