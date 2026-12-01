import os
import Testing
@testable import KeptAnalytics

/// The opt-out gate (issue #10). Port of `AnalyticsGateTest`.
///
/// The wrapper mutes itself rather than leaning on the SDK's `optOut()` alone: the SDK is not set
/// up in tests or in a build without a project token, and "the user said no" has to hold either
/// way. Recording every hand-off to the SDK also pins the ordering that makes the toggle honest —
/// the `analytics_opt_out` event has to reach the SDK before the SDK is told to stop.
struct AnalyticsGateTests {

    /// What `AnalyticsInitializer` registers, in the order it registers them: the three it
    /// registers itself, then the two the app keeps up to date.
    private func registerAllSuperProperties(_ a: Recorder, streak: Int = 7) {
        a.register(key: "app_version", value: "1.0")
        a.register(key: "os_version", value: "18.2")
        a.register(key: "device_model", value: "iPhone17,1")
        a.register(key: "habit_count", value: 2)
        a.register(key: "streak", value: streak)
    }

    private func allSuperProperties(streak: Int = 7) -> [String: AnalyticsScalar] {
        [
            "app_version": .string("1.0"), "os_version": .string("18.2"), "device_model": .string("iPhone17,1"),
            "habit_count": .int(2), "streak": .int(streak),
        ]
    }

    @Test func onByDefaultEverythingReachesTheSdk() {
        let a = Recorder()
        #expect(a.enabled)
        a.capture(event: "habit_completed", properties: ["before_due": true])
        a.screen(name: "Home")
        a.register(key: "streak", value: 3)
        #expect(a.sent == ["capture:habit_completed", "screen:Home", "register:streak=3"])
    }

    @Test func optingOutReportsItselfBeforeTheSdkIsMuted() {
        let a = Recorder()
        a.setEnabled(false)
        #expect(a.sent == ["capture:analytics_opt_out", "optOut"])
        #expect(!a.enabled)
    }

    @Test func nothingIsReportedWhileOptedOut() {
        let a = Recorder()
        a.setEnabled(false)
        a.clearSent()
        a.capture(event: "habit_completed")
        a.screen(name: "Home")
        #expect(a.sent == [])
    }

    /// A super property is bookkeeping, not a report: it travels with future events and sends
    /// nothing by itself. Dropping it while muted lost every one of them for a user who opted out
    /// and back in, because the sources behind them only speak when the value changes.
    @Test func superPropertiesSurviveAnOptOutAndOptInCycle() {
        let a = Recorder()
        registerAllSuperProperties(a, streak: 1)
        a.setEnabled(false)

        // The streak moved while the user was opted out. Its source reports a value once, so this
        // is the only registration there will ever be for the value 7.
        a.register(key: "streak", value: 7)

        a.setEnabled(true)
        #expect(a.superProperties == allSuperProperties(streak: 7))
    }

    /// A user who launches already opted out, then changes their mind, is not left with none.
    @Test func superPropertiesRegisteredWhileOptedOutAreThereAfterOptingIn() {
        let a = Recorder()
        a.restore(false)
        registerAllSuperProperties(a)
        #expect(a.superProperties == allSuperProperties())

        a.setEnabled(true)
        a.clearSent()
        a.capture(event: "habit_completed")
        #expect(a.sent == ["capture:habit_completed"])
        #expect(a.superProperties == allSuperProperties())
    }

    @Test func optingBackInUnmutesTheSdkBeforeReportingItself() {
        let a = Recorder()
        a.setEnabled(false)
        a.clearSent()
        a.setEnabled(true)
        #expect(a.sent == ["optIn", "capture:analytics_opt_in"])
        #expect(a.enabled)
    }

    @Test func settingTheToggleToWhatItAlreadyIsReportsNothing() {
        let a = Recorder()
        a.setEnabled(true)
        #expect(a.sent == [])
        a.setEnabled(false)
        a.clearSent()
        a.setEnabled(false)
        #expect(a.sent == [])
    }

    /// Startup applies the stored preference; the user did not just change anything, so no event.
    @Test func restoringTheStoredPreferenceIsSilent() {
        let a = Recorder()
        a.restore(false)
        #expect(!a.enabled)
        #expect(a.sent == ["optOut"])

        let b = Recorder()
        b.restore(true)
        #expect(b.enabled)
        #expect(b.sent == ["optIn"])
    }

    /// A restored opt-out still mutes captures, even though it fired no event.
    @Test func aRestoredOptOutMutesCaptures() {
        let a = Recorder()
        a.restore(false)
        a.clearSent()
        a.capture(event: "day_completed")
        #expect(a.sent == [])
    }

    @Test func theNoOpImplementationNeverThrows() {
        let a = NoOpAnalytics()
        a.capture(event: "habit_completed", properties: ["before_due": true])
        a.screen(name: "Home")
        a.register(key: "streak", value: 1)
        a.setEnabled(false)
        a.restore(true)
        #expect(a.enabled)
    }
}

/// The gate in front of a sink that writes down every hand-off to the SDK. Android's `Recorder`
/// subclasses `GatedAnalytics`; here the gate is final, so the recorder is the sink behind one.
struct Recorder: Analytics {

    private final class Sink: AnalyticsSink {
        struct State {
            var sent: [String] = []
            var superProperties: [String: AnalyticsScalar] = [:]
        }

        let state = OSAllocatedUnfairLock(initialState: State())

        func sendCapture(event: String, properties: [String: any AnalyticsValue]) {
            state.withLock { $0.sent.append("capture:\(event)") }
        }

        func sendScreen(name: String, properties: [String: any AnalyticsValue]) {
            state.withLock { $0.sent.append("screen:\(name)") }
        }

        func sendRegister(key: String, value: any AnalyticsValue) {
            let scalar = value.analyticsScalar
            state.withLock {
                $0.sent.append("register:\(key)=\(scalar.text)")
                $0.superProperties[key] = scalar
            }
        }

        func sendOptOut() {
            state.withLock { $0.sent.append("optOut") }
        }

        func sendOptIn() {
            state.withLock { $0.sent.append("optIn") }
        }
    }

    private let sink: Sink
    private let gated: GatedAnalytics

    init() {
        sink = Sink()
        gated = GatedAnalytics(sink)
    }

    var sent: [String] { sink.state.withLock { $0.sent } }

    /// Stands in for the SDK's persisted super properties, which outlive an opt-out.
    var superProperties: [String: AnalyticsScalar] { sink.state.withLock { $0.superProperties } }

    func clearSent() {
        sink.state.withLock { $0.sent.removeAll() }
    }

    var enabled: Bool { gated.enabled }

    func capture(event: String, properties: [String: any AnalyticsValue]) {
        gated.capture(event: event, properties: properties)
    }

    func screen(name: String, properties: [String: any AnalyticsValue]) {
        gated.screen(name: name, properties: properties)
    }

    func register(key: String, value: any AnalyticsValue) {
        gated.register(key: key, value: value)
    }

    func restore(_ enabled: Bool) {
        gated.restore(enabled)
    }

    func setEnabled(_ enabled: Bool) {
        gated.setEnabled(enabled)
    }
}

extension AnalyticsScalar {
    /// The value as Kotlin's string template prints it.
    fileprivate var text: String {
        switch self {
        case let .bool(value): "\(value)"
        case let .int(value): "\(value)"
        case let .string(value): value
        }
    }
}
