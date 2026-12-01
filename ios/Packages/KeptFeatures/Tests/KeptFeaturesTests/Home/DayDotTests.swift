// Port of feature/home/DayDotTest.kt.

import KeptData
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// The week row's dot for a closed day (spec, Home). Pure: no view.
struct DayDotTests {
    private func record(counted: Bool = false, shield: Bool = false, writtenOff: Bool = false, unprotected: Bool = false) -> DayRecordEntity {
        DayRecordEntity(
            date: "2026-09-05", habitsDone: 1, habitsTotal: 2, breaksUsed: writtenOff ? 4 : 0,
            unprotected: unprotected, broken: writtenOff, writtenOff: writtenOff, countedForStreak: counted,
            shieldConsumed: shield, finalized: true
        )
    }

    @Test func aShieldedDayIsShielded() {
        #expect(dayDot(isToday: false, record: record(shield: true), todayKept: false) == .shielded)
    }

    @Test func aWrittenOffDayIsNeverShownAsSavedByTheShieldIssue143() {
        // A record from a build before #143 could carry both flags; the shield could not save it.
        #expect(dayDot(isToday: false, record: record(shield: true, writtenOff: true), todayKept: false) == .missed)
    }

    @Test func anUnprotectedDayThatWasAlsoWrittenOffIsMissedNotHollow() {
        #expect(dayDot(isToday: false, record: record(writtenOff: true, unprotected: true), todayKept: false) == .missed)
    }
}
