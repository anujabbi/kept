import Testing
@testable import KeptCore

/// Port of `EvolutionTest` in the Android app's `RulesTest.kt`.
struct EvolutionTests {
    @Test func formThresholds() {
        #expect(SprigForm.forStreak(0) == .sprig)
        #expect(SprigForm.forStreak(2) == .sprig)
        #expect(SprigForm.forStreak(3) == .bud)
        #expect(SprigForm.forStreak(7) == .bloom)
        #expect(SprigForm.forStreak(20) == .thicket)
        #expect(SprigForm.forStreak(30) == .grove)
        #expect(SprigForm.forStreak(99) == .ancient)
        #expect(SprigForm.forStreak(500) == .celestial)
    }

    @Test func nextFormAfterCurrent() {
        #expect(SprigForm.next(after: .sprig) == .bud)
        #expect(SprigForm.next(after: .celestial) == nil)
    }
}
