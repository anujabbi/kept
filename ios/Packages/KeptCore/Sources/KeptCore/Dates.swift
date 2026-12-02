import Foundation

// Stand-ins for the java.time types the Android domain code uses, so the rules port line for line
// and never touch `Date`'s time-zone-dependent calendar maths by accident. Only `LocalDateTime` ↔
// `Instant` conversion needs a time zone, and it takes one explicitly.

/// ISO day of week, numbered like `java.time.DayOfWeek`: Monday is 1, Sunday is 7.
public enum DayOfWeek: Int, CaseIterable, Sendable, Hashable {
    case monday = 1, tuesday, wednesday, thursday, friday, saturday, sunday

    public var value: Int { rawValue }

    /// The upper-case English name, as `java.time.DayOfWeek.name`: "MONDAY".
    public var name: String {
        switch self {
        case .monday: "MONDAY"
        case .tuesday: "TUESDAY"
        case .wednesday: "WEDNESDAY"
        case .thursday: "THURSDAY"
        case .friday: "FRIDAY"
        case .saturday: "SATURDAY"
        case .sunday: "SUNDAY"
        }
    }

    public func plus(_ days: Int) -> DayOfWeek {
        DayOfWeek(rawValue: Self.floorMod(rawValue - 1 + days, 7) + 1) ?? .monday
    }

    static func floorMod(_ a: Int, _ b: Int) -> Int { ((a % b) + b) % b }
}

/// A calendar date with no time and no zone, like `java.time.LocalDate`. Prints as ISO `yyyy-MM-dd`.
public struct LocalDate: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(_ year: Int, _ month: Int, _ day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public static func of(_ year: Int, _ month: Int, _ day: Int) -> LocalDate { LocalDate(year, month, day) }

    /// Days since 1970-01-01 (Howard Hinnant's `days_from_civil`).
    public func toEpochDay() -> Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    public static func ofEpochDay(_ epochDay: Int) -> LocalDate {
        let z = epochDay + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        return LocalDate(yoe + era * 400 + (m <= 2 ? 1 : 0), m, d)
    }

    public func plusDays(_ days: Int) -> LocalDate { .ofEpochDay(toEpochDay() + days) }
    public func minusDays(_ days: Int) -> LocalDate { plusDays(-days) }
    public func plusWeeks(_ weeks: Int) -> LocalDate { plusDays(weeks * 7) }
    public func minusWeeks(_ weeks: Int) -> LocalDate { plusDays(-weeks * 7) }

    public var dayOfWeek: DayOfWeek {
        // 1970-01-01 was a Thursday.
        DayOfWeek(rawValue: DayOfWeek.floorMod(toEpochDay() + 3, 7) + 1) ?? .monday
    }

    /// `ChronoUnit.DAYS.between(self, other)`: positive when `other` is later.
    public func daysUntil(_ other: LocalDate) -> Int { other.toEpochDay() - toEpochDay() }

    public func isBefore(_ other: LocalDate) -> Bool { self < other }
    public func isAfter(_ other: LocalDate) -> Bool { self > other }

    /// `with(TemporalAdjusters.previousOrSame(day))`.
    public func previousOrSame(_ day: DayOfWeek) -> LocalDate {
        minusDays(DayOfWeek.floorMod(dayOfWeek.value - day.value, 7))
    }

    /// `with(TemporalAdjusters.nextOrSame(day))`.
    public func nextOrSame(_ day: DayOfWeek) -> LocalDate {
        plusDays(DayOfWeek.floorMod(day.value - dayOfWeek.value, 7))
    }

    /// `IsoFields.WEEK_BASED_YEAR`: the year the ISO week (Monday start) belongs to.
    public var isoWeekBasedYear: Int { thursdayOfIsoWeek.year }

    /// `IsoFields.WEEK_OF_WEEK_BASED_YEAR`: 1 to 53.
    public var isoWeekOfWeekBasedYear: Int {
        let thursday = thursdayOfIsoWeek
        return (thursday.toEpochDay() - LocalDate(thursday.year, 1, 1).toEpochDay()) / 7 + 1
    }

    private var thursdayOfIsoWeek: LocalDate { plusDays(4 - dayOfWeek.value) }

    public func atTime(_ hour: Int, _ minute: Int) -> LocalDateTime {
        LocalDateTime(date: self, time: LocalTime(hour, minute))
    }

    public func atStartOfDay() -> LocalDateTime { atTime(0, 0) }

    /// ISO `yyyy-MM-dd`, as `LocalDate.toString()`. This is the key the stores use for a day.
    public var description: String {
        func pad(_ n: Int, _ width: Int) -> String {
            let s = String(n)
            return String(repeating: "0", count: max(0, width - s.count)) + s
        }
        return "\(pad(year, 4))-\(pad(month, 2))-\(pad(day, 2))"
    }

    /// Reads ISO `yyyy-MM-dd`. Nil for anything else, where `LocalDate.parse` would throw.
    public static func parse(_ text: String) -> LocalDate? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1...12).contains(m), d >= 1 else { return nil }
        let date = LocalDate(y, m, d)
        // Reject days past the end of the month: a real date survives the round trip.
        return LocalDate.ofEpochDay(date.toEpochDay()) == date ? date : nil
    }

    public static func < (a: LocalDate, b: LocalDate) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }
}

/// A time of day with no date and no zone, like `java.time.LocalTime`.
public struct LocalTime: Hashable, Comparable, Sendable {
    public let hour: Int
    public let minute: Int
    public let second: Int

    public init(_ hour: Int, _ minute: Int, _ second: Int = 0) {
        self.hour = hour
        self.minute = minute
        self.second = second
    }

    public static func of(_ hour: Int, _ minute: Int, _ second: Int = 0) -> LocalTime { LocalTime(hour, minute, second) }

    public static func ofMinuteOfDay(_ minuteOfDay: Int) -> LocalTime { LocalTime(minuteOfDay / 60, minuteOfDay % 60) }

    public var minuteOfDay: Int { hour * 60 + minute }
    public var secondOfDay: Int { minuteOfDay * 60 + second }

    public func isBefore(_ other: LocalTime) -> Bool { self < other }
    public func isAfter(_ other: LocalTime) -> Bool { self > other }

    public static func < (a: LocalTime, b: LocalTime) -> Bool { a.secondOfDay < b.secondOfDay }
}

/// A date and a time with no zone, like `java.time.LocalDateTime`.
public struct LocalDateTime: Hashable, Comparable, Sendable {
    public let date: LocalDate
    public let time: LocalTime

    public init(date: LocalDate, time: LocalTime) {
        self.date = date
        self.time = time
    }

    public static func of(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, _ second: Int = 0) -> LocalDateTime {
        LocalDateTime(date: LocalDate(year, month, day), time: LocalTime(hour, minute, second))
    }

    public func toLocalDate() -> LocalDate { date }
    public func toLocalTime() -> LocalTime { time }

    public func plusDays(_ days: Int) -> LocalDateTime { LocalDateTime(date: date.plusDays(days), time: time) }
    public func minusDays(_ days: Int) -> LocalDateTime { plusDays(-days) }

    public func isBefore(_ other: LocalDateTime) -> Bool { self < other }
    public func isAfter(_ other: LocalDateTime) -> Bool { self > other }

    /// `atZone(zone).toInstant()`. A time skipped by a clock change moves forward, as in java.time.
    public func toInstant(zone: TimeZone) -> Instant {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let components = DateComponents(
            year: date.year, month: date.month, day: date.day,
            hour: time.hour, minute: time.minute, second: time.second
        )
        let resolved = calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
        return Instant.ofEpochMilli(Int((resolved.timeIntervalSince1970 * 1000).rounded()))
    }

    public static func < (a: LocalDateTime, b: LocalDateTime) -> Bool {
        a.date != b.date ? a.date < b.date : a.time < b.time
    }
}

/// A point in time, like `java.time.Instant`, held as milliseconds since the Unix epoch.
public struct Instant: Hashable, Comparable, Sendable {
    public let epochMilli: Int

    public init(epochMilli: Int) { self.epochMilli = epochMilli }

    public static func ofEpochMilli(_ epochMilli: Int) -> Instant { Instant(epochMilli: epochMilli) }
    public static func ofEpochSecond(_ epochSecond: Int) -> Instant { Instant(epochMilli: epochSecond * 1000) }

    public init(_ date: Date) { self.init(epochMilli: Int((date.timeIntervalSince1970 * 1000).rounded())) }

    public var date: Date { Date(timeIntervalSince1970: Double(epochMilli) / 1000) }

    public func toEpochMilli() -> Int { epochMilli }

    public func plusMillis(_ millis: Int) -> Instant { Instant(epochMilli: epochMilli + millis) }
    public func minusMillis(_ millis: Int) -> Instant { plusMillis(-millis) }
    public func plusSeconds(_ seconds: Int) -> Instant { plusMillis(seconds * 1000) }
    public func minusSeconds(_ seconds: Int) -> Instant { plusMillis(-seconds * 1000) }

    public func isBefore(_ other: Instant) -> Bool { self < other }
    public func isAfter(_ other: Instant) -> Bool { self > other }

    /// `Duration.between(self, other).toMillis()`: positive when `other` is later.
    public func millisUntil(_ other: Instant) -> Int { other.epochMilli - epochMilli }

    /// `atZone(zone).toLocalDateTime()`.
    public func toLocalDateTime(zone: TimeZone) -> LocalDateTime {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return LocalDateTime(
            date: LocalDate(c.year ?? 1970, c.month ?? 1, c.day ?? 1),
            time: LocalTime(c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
        )
    }

    public func toLocalDate(zone: TimeZone) -> LocalDate { toLocalDateTime(zone: zone).date }
    public func toLocalTime(zone: TimeZone) -> LocalTime { toLocalDateTime(zone: zone).time }

    public static func < (a: Instant, b: Instant) -> Bool { a.epochMilli < b.epochMilli }
}

/// Lengths of time in milliseconds, where the Android code uses `java.time.Duration`.
public enum Millis {
    public static let perSecond = 1000
    public static let perMinute = 60_000
    public static let perHour = 3_600_000
    public static let perDay = 86_400_000

    public static func ofSeconds(_ n: Int) -> Int { n * perSecond }
    public static func ofMinutes(_ n: Int) -> Int { n * perMinute }
    public static func ofHours(_ n: Int) -> Int { n * perHour }
    public static func ofDays(_ n: Int) -> Int { n * perDay }
}
