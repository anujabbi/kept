import KeptCore
import KeptData
import Testing
@testable import KeptFeatures

struct CombineLatestTests {
    @Test func yieldsOnceEverySourceHasAValueThenOnEveryChange() async {
        let (numbers, numberInput) = AsyncStream<Int>.makeStream()
        let (words, wordInput) = AsyncStream<String>.makeStream()
        var seen: [String] = []
        let combined = combineLatest(numbers, words)
        numberInput.yield(1)
        wordInput.yield("a")
        var iterator = combined.makeAsyncIterator()
        if let first = await iterator.next() { seen.append("\(first.0)\(first.1)") }
        numberInput.yield(2)
        if let second = await iterator.next() { seen.append("\(second.0)\(second.1)") }
        wordInput.yield("b")
        if let third = await iterator.next() { seen.append("\(third.0)\(third.1)") }
        #expect(seen == ["1a", "2a", "2b"])
    }
}

struct DependenciesTests {
    @Test func inMemoryDependenciesSeedAndRead() async throws {
        let clock = TestClock(LocalDate(2026, 12, 1).atTime(8, 0).toInstant(zone: .gmt))
        let deps = try Dependencies.inMemory(time: clock.time)
        try await deps.seeder.seedIfNeeded()
        let today = try await deps.habits.today()
        #expect(today.total == 2)
        #expect(try await deps.sprig.current().streakDays == 12)
        await deps.stateChanged()
    }
}
