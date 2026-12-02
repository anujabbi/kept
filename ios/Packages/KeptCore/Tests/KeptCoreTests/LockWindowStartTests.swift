import Foundation
import Testing
@testable import KeptCore

/// Port of `LockWindowStartTest.kt`. The clamp the watchdog probes from (issue #2). Everything the
/// watchdog concludes about a day rests on this instant, so the wrapping-window case is the one
/// that matters: get it wrong and a phone used last night marks this morning unprotected.
struct LockWindowStartTests {
    private let zone = TimeZone(identifier: "Europe/London")!
    private let sevenAm = 7 * 60
    private let tenPm = 22 * 60

    private func startFor(_ nowLocal: String, _ lockFromMinute: Int) -> LocalDateTime {
        LockWindowStart.instantFor(nowLocal: .parse(nowLocal), lockFromMinute: lockFromMinute, zone: zone)
            .toLocalDateTime(zone: zone)
    }

    @Test func aNormalWindowStartsThisMorning() {
        #expect(startFor("2026-09-13T09:30", sevenAm) == .parse("2026-09-13T07:00"))
    }

    @Test func aWrappingWindowAskedAfterMidnightStartedYesterday() {
        // 22:00 -> 06:00, asked at 02:00. Today's 22:00 has not happened yet, so the window the
        // phone is inside began last night.
        #expect(startFor("2026-09-13T02:00", tenPm) == .parse("2026-09-12T22:00"))
    }

    @Test func aWrappingWindowAskedInTheEveningStartedTonight() {
        #expect(startFor("2026-09-13T23:30", 23 * 60 + 10) == .parse("2026-09-13T23:10"))
    }

    @Test func theBoundaryMinuteBelongsToTheWindowItOpens() {
        #expect(startFor("2026-09-13T07:00", sevenAm) == .parse("2026-09-13T07:00"))
    }

    @Test func askedBeforeANormalWindowOpensTheAnswerIsYesterdaysWindow() {
        // Not a case the watchdog probes (it only asks while the lock should be active), but the
        // answer must still be a real past instant rather than one in the future, or the clamp
        // would exclude every event there is.
        #expect(startFor("2026-09-13T06:00", sevenAm) == .parse("2026-09-12T07:00"))
    }
}
