import KeptCore
import Testing
@testable import KeptData

/// Port of `TodaySummaryTest`. The give-up time as the UI sees it (issue #7): a late tick is done,
/// but does not count.
struct TodaySummaryTests {
    private let due = 1_000_000

    private func habit(_ id: Int, _ title: String) -> HabitEntity {
        HabitEntity(id: id, title: title, iconKey: "run", proofType: .manual, targetValue: 1, unit: "", createdAt: 0)
    }

    private func entry(_ habitId: Int, _ at: Int?) -> HabitEntryEntity {
        HabitEntryEntity(habitId: habitId, date: "2026-09-05", progressValue: at == nil ? 0 : 1, completedAt: at)
    }

    private func today(_ completedAt: Int?...) -> TodaySummary {
        TodaySummary(
            habits: completedAt.enumerated().map { i, at in
                let id = i + 1
                return HabitToday(habit: habit(id, "Habit \(id)"), entry: at.map { entry(id, $0) }, dueMillis: due)
            }
        )
    }

    @Test func aTickBeforeTheGiveUpTimeCounts() {
        let s = today(due - 1)
        #expect(s.habits[0].countsToday)
        #expect(!s.habits[0].late)
        #expect(s.allDoneOnTime)
        #expect(!s.anyLate)
    }

    @Test func aTickAtOrAfterTheGiveUpTimeIsDoneButLate() {
        let s = today(due)
        #expect(s.habits[0].isDone)
        #expect(!s.habits[0].countsToday)
        #expect(s.habits[0].late)
        #expect(s.allDone)
        #expect(!s.allDoneOnTime)
        #expect(s.anyLate)
    }

    @Test func oneLateHabitIsEnoughToStopTheDayCounting() {
        let s = today(due - 5_000, due + 5_000)
        #expect(s.done == 2)
        #expect(s.doneOnTime == 1)
        #expect(s.allDone)
        #expect(!s.allDoneOnTime)
    }

    @Test func anUntouchedHabitIsNeitherDoneNorLate() {
        let s = today(nil)
        #expect(!s.habits[0].isDone)
        #expect(!s.habits[0].late)
        #expect(!s.allDoneOnTime)
        #expect(!s.anyLate)
    }
}
