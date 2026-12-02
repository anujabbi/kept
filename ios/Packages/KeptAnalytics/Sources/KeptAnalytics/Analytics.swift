// Port of core/analytics/Analytics.kt.

import Foundation
import os

/// A property value: a `Bool`, an `Int` or a `String`, which is all the Android app ever sends
/// (`Map<String, Any>` there). Those three conform and nothing else does, so a model, a date or an
/// enum case does not compile as a property: it has to be turned into one of the three on purpose.
///
/// A `String` here is only ever a version, a device model or one of the fixed values in
/// `AnalyticsValues`. Never a habit title, an app name or a label: see `Analytics`.
public protocol AnalyticsValue: Sendable {
    /// The value as the SDK is handed it.
    var analyticsScalar: AnalyticsScalar { get }
}

/// The three shapes a property value can take.
public enum AnalyticsScalar: Equatable, Sendable {
    case bool(Bool)
    case int(Int)
    case string(String)
}

extension Bool: AnalyticsValue {
    public var analyticsScalar: AnalyticsScalar { .bool(self) }
}

extension Int: AnalyticsValue {
    public var analyticsScalar: AnalyticsScalar { .int(self) }
}

extension String: AnalyticsValue {
    public var analyticsScalar: AnalyticsScalar { .string(self) }
}

/// Everything KEPT reports (issue #10).
///
/// One seam in front of PostHog so the app never talks to the SDK directly. That buys three things:
/// events can be muted without the SDK's cooperation, a test can inject `NoOpAnalytics` and get a
/// silent build, and the opt-out rule lives in one place instead of at every call site.
///
/// KEPT never calls `identify`. The distinct ID is the SDK's random anonymous one, and no event
/// carries a name, an email, a habit title, an app label, or **anything that says which app** — not
/// the app the lock stepped in front of and not the one the user made an exception for. The apps
/// you open never leave the device, which every privacy surface promises and
/// `AnalyticsPropertyNamesTests` enforces against the source.
///
/// Event names, property names and the fixed property values are the constants in
/// `AnalyticsEvents.swift`; screen names are in `Screens`.
public protocol Analytics: Sendable {

    /// False while the user has "Send anonymous usage data" off.
    var enabled: Bool { get }

    func capture(event: String, properties: [String: any AnalyticsValue])

    /// A `$screen` view. `name` becomes `$screen_name`.
    func screen(name: String, properties: [String: any AnalyticsValue])

    /// A super property: sent with every event from here on, and persisted across sessions.
    ///
    /// Not gated by `enabled`. Registering reports nothing by itself, and the values behind these
    /// come from sources that only speak when the value changes — dropping one while the user is
    /// opted out would lose it for the rest of the process, so a user who opted out and back in
    /// would send events with no super properties at all.
    func register(key: String, value: any AnalyticsValue)

    /// Applies the preference stored in Settings at startup. Silent: the user did not just decide
    /// anything, so neither `analytics_opt_in` nor `analytics_opt_out` belongs here.
    func restore(_ enabled: Bool)

    /// The Settings toggle. Reports the change itself, on whichever side of it can still be heard.
    func setEnabled(_ enabled: Bool)
}

/// Kotlin's `properties = emptyMap()` default. A protocol requirement cannot carry one, so the
/// call without properties is its own overload.
extension Analytics {
    public func capture(event: String) {
        capture(event: event, properties: [:])
    }

    /// A `$screen` view. `name` becomes `$screen_name`.
    public func screen(name: String) {
        screen(name: name, properties: [:])
    }
}

/// The five hand-offs to the SDK. On Android these are the `protected abstract` members of
/// `GatedAnalytics`; here they are a protocol the gate holds one of, so the gate itself can be a
/// final class. Nothing but `GatedAnalytics` calls them.
public protocol AnalyticsSink: Sendable {
    func sendCapture(event: String, properties: [String: any AnalyticsValue])
    func sendScreen(name: String, properties: [String: any AnalyticsValue])
    func sendRegister(key: String, value: any AnalyticsValue)
    func sendOptOut()
    func sendOptIn()
}

/// The opt-out gate, kept separate from the SDK.
///
/// The SDK's own `optOut()` alone would not be enough: the SDK is not set up at all in tests or in
/// a build with no project token, so "the user said no" has to be enforced here to be true
/// everywhere and testable anywhere.
public final class GatedAnalytics: Analytics {

    public static let eventOptIn = AnalyticsEvents.analyticsOptIn
    public static let eventOptOut = AnalyticsEvents.analyticsOptOut

    private let sink: any AnalyticsSink

    /// Read on every `capture` and `screen`, from any thread, without waiting for `gate`.
    private let on = OSAllocatedUnfairLock(initialState: true)

    /// Guards every flip of `on`. `setEnabled` and `restore` both read the flag and then act on it,
    /// and they can race: the stored preference is restored at launch while the user is already
    /// tapping the Settings switch. Unsynchronized, the two could interleave their
    /// `sendOptIn`/`sendOptOut` calls and leave the SDK disagreeing with the flag.
    ///
    /// Recursive, as a JVM monitor is: `setEnabled` reports itself through `capture` while it holds
    /// the lock.
    private let gate = NSRecursiveLock()

    public init(_ sink: any AnalyticsSink) {
        self.sink = sink
    }

    public var enabled: Bool { on.withLock { $0 } }

    public func capture(event: String, properties: [String: any AnalyticsValue]) {
        guard enabled else { return }
        sink.sendCapture(event: event, properties: properties)
    }

    public func screen(name: String, properties: [String: any AnalyticsValue]) {
        guard enabled else { return }
        sink.sendScreen(name: name, properties: properties)
    }

    /// Deliberately ungated — see `Analytics.register(key:value:)`.
    public func register(key: String, value: any AnalyticsValue) {
        sink.sendRegister(key: key, value: value)
    }

    public func restore(_ enabled: Bool) {
        gate.withLock {
            on.withLock { $0 = enabled }
            if enabled { sink.sendOptIn() } else { sink.sendOptOut() }
        }
    }

    public func setEnabled(_ enabled: Bool) {
        gate.withLock {
            if enabled == self.enabled { return }
            if enabled {
                // Unmute first, or the event announcing the opt-in would be dropped by its own gate.
                sink.sendOptIn()
                on.withLock { $0 = true }
                capture(event: Self.eventOptIn)
            } else {
                // The last thing sent before the gate closes, so a project can see people leaving.
                capture(event: Self.eventOptOut)
                on.withLock { $0 = false }
                sink.sendOptOut()
            }
        }
    }
}

/// Reports nothing. Used by tests and previews that build a model by hand.
public final class NoOpAnalytics: Analytics {

    private struct Sink: AnalyticsSink {
        func sendCapture(event: String, properties: [String: any AnalyticsValue]) {}
        func sendScreen(name: String, properties: [String: any AnalyticsValue]) {}
        func sendRegister(key: String, value: any AnalyticsValue) {}
        func sendOptOut() {}
        func sendOptIn() {}
    }

    private let gated = GatedAnalytics(Sink())

    public init() {}

    public var enabled: Bool { gated.enabled }

    public func capture(event: String, properties: [String: any AnalyticsValue]) {
        gated.capture(event: event, properties: properties)
    }

    public func screen(name: String, properties: [String: any AnalyticsValue]) {
        gated.screen(name: name, properties: properties)
    }

    public func register(key: String, value: any AnalyticsValue) {
        gated.register(key: key, value: value)
    }

    public func restore(_ enabled: Bool) {
        gated.restore(enabled)
    }

    public func setEnabled(_ enabled: Bool) {
        gated.setEnabled(enabled)
    }
}
