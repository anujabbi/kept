import Foundation
import Testing
@testable import KeptCore

// Helpers shared by the tests ported from the Android app's `core/domain` unit tests: the few
// Kotlin and java.time calls the tests use that the Swift code under test has no need for.

extension Collection {
    /// Kotlin's `single()`: the only element. Fails the test when there is not exactly one.
    func single(sourceLocation: SourceLocation = #_sourceLocation) throws -> Element {
        try #require(count == 1, "expected exactly one element, got \(count)", sourceLocation: sourceLocation)
        return self[startIndex]
    }
}

extension LocalDateTime {
    /// `LocalDateTime.parse("2026-09-13T09:30")` for a literal in a test; seconds are optional.
    static func parse(_ text: String) -> LocalDateTime {
        let parts = text.split(separator: "T")
        let time = parts[1].split(separator: ":").map { Int($0)! }
        return LocalDateTime(date: LocalDate.parse(String(parts[0]))!, time: LocalTime(time[0], time[1], time.count > 2 ? time[2] : 0))
    }
}

extension Instant {
    /// `Instant.parse("2026-11-21T12:00:00Z")` for a literal in a test: UTC, whole seconds.
    static func parse(_ text: String) -> Instant {
        precondition(text.hasSuffix("Z"), "only UTC instants are written in the tests")
        let local = LocalDateTime.parse(String(text.dropLast()))
        return .ofEpochSecond(local.date.toEpochDay() * 86_400 + local.time.secondOfDay)
    }
}

extension String {
    /// Kotlin's `replace(nbsp, ' ')`: the copy with its no-break spaces as plain ones.
    func plain(_ nbsp: Character = "\u{00A0}") -> String { replacingOccurrences(of: String(nbsp), with: " ") }
}

/// Kotlin's `value.copy(a = 1)`: the value with some of its properties changed.
func copy<T>(_ value: T, _ change: (inout T) -> Void) -> T {
    var changed = value
    change(&changed)
    return changed
}

/// Thrown where a Kotlin test casts a sealed value to one of its subclasses (`x as Foo.Bar`) and
/// the Swift enum turns out to be another case: the test fails, as the cast would have.
struct UnexpectedCase: Error, CustomStringConvertible {
    var description: String

    init(_ value: Any, expected: String) { description = "expected \(expected), got \(value)" }
}

/// Kotlin's `Pair` (`a to b`), for the tests that compare two values at once. The Swift code under
/// test returns a tuple where Kotlin returns a `Pair`.
struct Pair<A: Equatable, B: Equatable>: Equatable {
    var first: A
    var second: B

    init(_ first: A, _ second: B) {
        self.first = first
        self.second = second
    }

    init(_ tuple: (A, B)) { self.init(tuple.0, tuple.1) }
}
