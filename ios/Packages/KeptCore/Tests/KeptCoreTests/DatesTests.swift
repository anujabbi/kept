import Foundation
import Testing
@testable import KeptCore

/// `Dates.swift` is new code (the Android app uses java.time), so it gets tests of its own.
struct DatesTests {
    @Test func epochDayRoundTripsAcrossLeapYearsAndCenturies() {
        #expect(LocalDate(1970, 1, 1).toEpochDay() == 0)
        #expect(LocalDate(2026, 12, 1).toEpochDay() == 20_788)
        for epochDay in stride(from: -800_000, through: 800_000, by: 97) {
            #expect(LocalDate.ofEpochDay(epochDay).toEpochDay() == epochDay)
        }
        #expect(LocalDate(2024, 2, 28).plusDays(1) == LocalDate(2024, 2, 29))
        #expect(LocalDate(2026, 2, 28).plusDays(1) == LocalDate(2026, 3, 1))
        #expect(LocalDate(2100, 2, 28).plusDays(1) == LocalDate(2100, 3, 1))
        #expect(LocalDate(2027, 1, 1).minusDays(1) == LocalDate(2026, 12, 31))
    }

    @Test func dayOfWeekMatchesTheCalendar() {
        #expect(LocalDate(1970, 1, 1).dayOfWeek == .thursday)
        #expect(LocalDate(2026, 12, 1).dayOfWeek == .tuesday)
        #expect(LocalDate(2026, 11, 29).dayOfWeek == .sunday)
        #expect(LocalDate(1969, 12, 31).dayOfWeek == .wednesday)
    }

    @Test func isoWeeksFollowJavaTime() {
        // Checked against java.time's IsoFields.
        #expect(LocalDate(2026, 12, 1).isoWeekOfWeekBasedYear == 49)
        #expect(LocalDate(2026, 12, 31).isoWeekOfWeekBasedYear == 53)
        #expect(LocalDate(2027, 1, 1).isoWeekOfWeekBasedYear == 53)
        #expect(LocalDate(2027, 1, 1).isoWeekBasedYear == 2026)
        #expect(LocalDate(2027, 1, 4).isoWeekOfWeekBasedYear == 1)
        #expect(LocalDate(2024, 12, 30).isoWeekOfWeekBasedYear == 1)
        #expect(LocalDate(2024, 12, 30).isoWeekBasedYear == 2025)
    }

    @Test func previousOrSameFindsTheWeekStart() {
        #expect(LocalDate(2026, 12, 1).previousOrSame(.sunday) == LocalDate(2026, 11, 29))
        #expect(LocalDate(2026, 11, 29).previousOrSame(.sunday) == LocalDate(2026, 11, 29))
        #expect(LocalDate(2026, 12, 1).nextOrSame(.saturday) == LocalDate(2026, 12, 5))
        #expect(LocalDate(2026, 12, 1).daysUntil(LocalDate(2026, 12, 5)) == 4)
    }

    @Test func printsAndParsesIso() {
        #expect(LocalDate(2026, 3, 7).description == "2026-03-07")
        #expect("\(LocalDate(2026, 12, 1))" == "2026-12-01")
        #expect(LocalDate.parse("2026-03-07") == LocalDate(2026, 3, 7))
        #expect(LocalDate.parse("2026-02-30") == nil)
        #expect(LocalDate.parse("2026-3-7") == nil)
        #expect(LocalDate.parse("") == nil)
    }

    @Test func localDateTimeAndInstantConvertThroughAZone() throws {
        let losAngeles = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let utc = try #require(TimeZone(identifier: "UTC"))
        let winter = LocalDate(2026, 12, 1).atTime(7, 0)
        #expect(winter.toInstant(zone: utc).epochMilli == 20_788 * 86_400_000 + 7 * 3_600_000)
        #expect(winter.toInstant(zone: losAngeles).epochMilli == 20_788 * 86_400_000 + 15 * 3_600_000)
        #expect(winter.toInstant(zone: losAngeles).toLocalDateTime(zone: losAngeles) == winter)
        // Summer time: seven hours behind UTC.
        let summer = LocalDate(2026, 7, 1).atTime(21, 30)
        #expect(summer.toInstant(zone: losAngeles).toLocalDateTime(zone: utc) == LocalDate(2026, 7, 2).atTime(4, 30))
        #expect(LocalDate(2026, 12, 1).atTime(0, 0) < LocalDate(2026, 12, 1).atTime(0, 1))
    }

    @Test func dayOfWeekArithmeticWraps() {
        #expect(DayOfWeek.sunday.plus(1) == .monday)
        #expect(DayOfWeek.monday.plus(-1) == .sunday)
        #expect(DayOfWeek.sunday.value == 7)
        #expect(DayOfWeek.wednesday.name == "WEDNESDAY")
    }
}
