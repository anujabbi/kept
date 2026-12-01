import Foundation
import Testing
@testable import KeptCore

/// Port of `GiveUpTimeTest.kt`. When a day's promise expires (issue #7). A lock window that wraps
/// midnight (22:00 -> 06:00) is supported by `LockPolicy.isWindowActive`, so the give-up time has to
/// follow it over midnight instead of landing at 06:00 on the morning the day started.
struct GiveUpTimeTests {
    private let zone = TimeZone(identifier: "Europe/London")!
    private let date = LocalDate.of(2026, 9, 5)

    private func millisAt(_ d: LocalDate, _ minuteOfDay: Int) -> Int {
        d.atTime(minuteOfDay / 60, minuteOfDay % 60).toInstant(zone: zone).toEpochMilli()
    }

    // A normal window: 07:00 -> 21:00.
    private let from = 7 * 60
    private let due = 21 * 60

    // A wrapping window: 22:00 -> 06:00.
    private let wrapFrom = 22 * 60
    private let wrapDue = 6 * 60

    @Test func aNormalWindowExpiresTheSameEvening() {
        #expect(!GiveUpTime.wraps(lockFromMinute: from, dueMinute: due))
        #expect(GiveUpTime.dateOf(date: date, lockFromMinute: from, dueMinute: due) == date)
        #expect(GiveUpTime.instantFor(date: date, lockFromMinute: from, dueMinute: due, zone: zone).toEpochMilli() == millisAt(date, due))
    }

    @Test func aWrappingWindowExpiresTheNextMorning() {
        #expect(GiveUpTime.wraps(lockFromMinute: wrapFrom, dueMinute: wrapDue))
        #expect(GiveUpTime.dateOf(date: date, lockFromMinute: wrapFrom, dueMinute: wrapDue) == date.plusDays(1))
        #expect(
            GiveUpTime.instantFor(date: date, lockFromMinute: wrapFrom, dueMinute: wrapDue, zone: zone).toEpochMilli()
                == millisAt(date.plusDays(1), wrapDue)
        )
    }

    @Test func aTickAfterTheWrappingWindowClosesDoesNotCount() {
        let tick = millisAt(date.plusDays(1), 6 * 60 + 1)
        #expect(!(tick < GiveUpTime.instantFor(date: date, lockFromMinute: wrapFrom, dueMinute: wrapDue, zone: zone).toEpochMilli()))
    }

    @Test func aWrappingWindowIsNeverPastDueDuringItsOwnCalendarDay() {
        // The old rule (minuteOfDay >= dueMinute) made 06:01 onwards permanently "too late".
        #expect(!GiveUpTime.isPastDue(minuteOfDay: 6 * 60 + 1, lockFromMinute: wrapFrom, dueMinute: wrapDue))
        #expect(!GiveUpTime.isPastDue(minuteOfDay: 23 * 60 + 30, lockFromMinute: wrapFrom, dueMinute: wrapDue))
    }

    @Test func aNormalWindowIsPastDueFromTheGiveUpMinuteOnwards() {
        #expect(!GiveUpTime.isPastDue(minuteOfDay: due - 1, lockFromMinute: from, dueMinute: due))
        #expect(GiveUpTime.isPastDue(minuteOfDay: due, lockFromMinute: from, dueMinute: due))
        #expect(GiveUpTime.isPastDue(minuteOfDay: due + 1, lockFromMinute: from, dueMinute: due))
    }
}
