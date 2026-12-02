import Foundation
import Testing
@testable import KeptCore

/// Port of `ReminderLadderTest.kt`. The three-step reminder ladder (issue #9): lock-window start,
/// due - 2 h, due - 30 min. The times are computed from the resolved give-up instant, so a window
/// that wraps midnight no longer collapses the middle step onto `lockFrom + 30`.
struct ReminderLadderTests {
    private let zone = TimeZone(identifier: "Europe/London")!
    private let date = LocalDate.of(2026, 9, 14)

    private func at(_ d: LocalDate, _ minuteOfDay: Int) -> Instant {
        d.atTime(minuteOfDay / 60, minuteOfDay % 60).toInstant(zone: zone)
    }

    private func steps(_ from: Int, _ due: Int, on: LocalDate? = nil) -> [ReminderLadder.Step] {
        ReminderLadder.stepsFor(date: on ?? date, lockFromMinute: from, dueMinute: due, zone: zone)
    }

    @Test func aNormalWindowFiresAllThreeSteps() {
        let s = steps(7 * 60, 21 * 60)
        #expect(s.map(\.kind) == [.morning, .beforeDue, .lastCall])
        #expect(s[0].at == at(date, 7 * 60))
        #expect(s[1].at == at(date, 19 * 60))
        #expect(s[2].at == at(date, 20 * 60 + 30))
    }

    @Test func minutesBeforeDueAreTheRealDelta() {
        let s = steps(7 * 60, 21 * 60)
        #expect(s[0].minutesBeforeDue == 14 * 60)
        #expect(s[1].minutesBeforeDue == 120)
        #expect(s[2].minutesBeforeDue == 30)
    }

    @Test func aWrappingWindowKeepsDueMinusTwoHoursInsteadOfCollapsingOntoTheStart() {
        // 22:00 -> 06:00. The old `(due - 120).coerceAtLeast(lockFrom + 30)` gave 22:30 because it
        // did the arithmetic on minute-of-day; the give-up moment is 06:00 the next morning.
        let s = steps(22 * 60, 6 * 60)
        #expect(s[0].at == at(date, 22 * 60))
        #expect(s[1].at == at(date.plusDays(1), 4 * 60))
        #expect(s[2].at == at(date.plusDays(1), 5 * 60 + 30))
        #expect(s[1].minutesBeforeDue == 120)
        #expect(s[2].minutesBeforeDue == 30)
    }

    @Test func aShortWindowFloorsTheMiddleStepAtTheStartPlusThirtyMinutes() {
        // 18:00 -> 19:00: due - 2 h is before the window even opens.
        let s = steps(18 * 60, 19 * 60)
        #expect(s.map(\.kind) == [.morning, .beforeDue])
        #expect(s[0].at == at(date, 18 * 60))
        #expect(s[1].at == at(date, 18 * 60 + 30))
        // Copy is phrased from the real delta, not from the "2 hours" the step is named after.
        #expect(s[1].minutesBeforeDue == 30)
    }

    @Test func aWindowShorterThanTheFloorFiresOnlyTheMorningStep() {
        let s = steps(18 * 60, 18 * 60 + 20)
        #expect(s.map(\.kind) == [.morning])
    }

    @Test func everyStepLandsStrictlyBeforeTheGiveUpMomentAndInOrder() {
        let due = GiveUpTime.instantFor(date: date, lockFromMinute: 20 * 60, dueMinute: 23 * 60, zone: zone)
        let s = steps(20 * 60, 23 * 60)
        #expect(s.allSatisfy { $0.at.isBefore(due) })
        #expect(s.map(\.at) == s.map(\.at).sorted())
        #expect(s.count == Set(s.map(\.at)).count)
    }

    @Test func theNextFiringIsTodaysWhenItIsStillAhead() throws {
        let now = at(date, 6 * 60)
        let step = ReminderLadder.nextFiring(kind: .morning, now: now, today: date, lockFromMinute: 7 * 60, dueMinute: 21 * 60, zone: zone)
        #expect(try #require(step).at == at(date, 7 * 60))
    }

    @Test func aStepAlreadyPastTodayMovesToTomorrow() throws {
        let now = at(date, 8 * 60)
        let step = ReminderLadder.nextFiring(kind: .morning, now: now, today: date, lockFromMinute: 7 * 60, dueMinute: 21 * 60, zone: zone)
        #expect(try #require(step).at == at(date.plusDays(1), 7 * 60))
    }

    @Test func aStepTheWindowHasNoRoomForIsNeverScheduled() {
        let now = at(date, 6 * 60)
        #expect(
            ReminderLadder.nextFiring(kind: .lastCall, now: now, today: date, lockFromMinute: 18 * 60, dueMinute: 18 * 60 + 20, zone: zone)
                == nil
        )
    }

    @Test func theDeadlineAheadOnANormalWindowIsTonights() {
        #expect(
            ReminderLadder.deadlineAhead(now: at(date, 19 * 60), today: date, lockFromMinute: 7 * 60, dueMinute: 21 * 60, zone: zone)
                == at(date, 21 * 60)
        )
    }

    @Test func theDeadlineAheadInTheSmallHoursOfAWrappingWindowIsThisMornings() {
        #expect(
            ReminderLadder.deadlineAhead(now: at(date, 2 * 60), today: date, lockFromMinute: 22 * 60, dueMinute: 6 * 60, zone: zone)
                == at(date, 6 * 60)
        )
    }

    @Test func theDeadlineAheadAfterAWrappingWindowClosesIsTheNextMornings() {
        #expect(
            ReminderLadder.deadlineAhead(now: at(date, 23 * 60), today: date, lockFromMinute: 22 * 60, dueMinute: 6 * 60, zone: zone)
                == at(date.plusDays(1), 6 * 60)
        )
    }

    @Test func aWrappingWindowStillHasYesterdaysLastCallAheadInTheSmallHours() throws {
        // 02:00 on the 14th sits inside the window that opened at 22:00 on the 13th.
        let now = at(date, 2 * 60)
        let step = ReminderLadder.nextFiring(kind: .lastCall, now: now, today: date, lockFromMinute: 22 * 60, dueMinute: 6 * 60, zone: zone)
        #expect(try #require(step).at == at(date, 5 * 60 + 30))
    }
}
