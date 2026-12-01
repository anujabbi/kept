import KeptCore
import Testing
@testable import KeptData

/// Port of `HabitLimitTest`. The 10-habit limit holds in the write, not only in the disabled
/// button (review on #149): two Add pages open at 9 habits must not save an 11th. A real
/// in-memory store.
struct HabitLimitTests {
    private let graph: KeptGraph

    init() throws {
        graph = KeptGraph(database: try .inMemory())
    }

    private func add(_ n: Int) async throws -> Int? {
        try await graph.habits.addHabitWithinLimit(title: "Habit \(n)", iconKey: "write", proofType: .manual, targetValue: 1, unit: "times")
    }

    @Test func twoSavesAtNineAddOnlyOne() async throws {
        for n in 1...9 { _ = try await add(n) }
        async let first = add(11)
        async let second = add(12)
        let results = try await [first, second]
        #expect(results.filter { $0 != nil }.count == 1)
        #expect(try await graph.database.habitDao().active().count == HabitLimits.maxHabits)
    }

    @Test func aRemovedHabitMakesRoomAgain() async throws {
        var ids: [Int] = []
        for n in 1...10 { ids.append(try #require(try await add(n))) }
        #expect(try await add(11) == nil)
        try await graph.habits.removeHabit(ids[0])
        #expect(try await add(11) != nil)
    }
}
