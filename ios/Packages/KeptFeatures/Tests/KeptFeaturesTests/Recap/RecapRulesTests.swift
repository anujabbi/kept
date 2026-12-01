// Port of feature/recap/RecapRulesTest.kt.

import KeptData
import Testing
@testable import KeptFeatures

/// `RecapRules.streakReset` decides whether the slipped-day recap may claim "Streak reset" (issue #16).
struct RecapRulesTests {
    private func day(
        _ date: String,
        _ streakEnd: Int,
        counted: Bool = false,
        shieldConsumed: Bool = false
    ) -> DayRecordEntity {
        DayRecordEntity(date: date, countedForStreak: counted, shieldConsumed: shieldConsumed, streakEnd: streakEnd, finalized: true)
    }

    @Test func aDayThatTookALiveStreakToZeroIsAReset() {
        #expect(RecapRules.streakReset(record: day("2026-09-15", 0), previous: day("2026-09-14", 5)))
    }

    @Test func aSlippedDayWhenTheStreakWasAlreadyZeroIsNotAReset() {
        #expect(!RecapRules.streakReset(record: day("2026-09-15", 0), previous: day("2026-09-14", 0)))
    }

    @Test func noPreviousDayMeansNoResetClaim() {
        #expect(!RecapRules.streakReset(record: day("2026-09-15", 0), previous: nil))
    }

    @Test func aShieldedDayIsNotAReset() {
        #expect(!RecapRules.streakReset(record: day("2026-09-15", 5, shieldConsumed: true), previous: day("2026-09-14", 5)))
    }

    @Test func aCountedDayIsNotAReset() {
        #expect(!RecapRules.streakReset(record: day("2026-09-15", 6, counted: true), previous: day("2026-09-14", 5)))
    }

    @Test func noRecordMeansNoResetClaim() {
        #expect(!RecapRules.streakReset(record: nil, previous: day("2026-09-14", 5)))
    }
}
