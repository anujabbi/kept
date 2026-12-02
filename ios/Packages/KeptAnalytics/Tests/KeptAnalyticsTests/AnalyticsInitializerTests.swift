import Dispatch
import KeptAnalytics
import Testing

/// `AnalyticsInitializer`, and the gate under the race it exists to settle. Android has no test
/// for either; these are new here.
struct AnalyticsInitializerTests {

    /// The opt-out has to land before anything else is sent.
    @Test func theStoredOptOutIsAppliedBeforeTheSuperPropertiesAreRegistered() {
        let a = Recorder()
        AnalyticsInitializer(analytics: a)
            .start(enabled: false, appVersion: "2.2", osVersion: "18.2", deviceModel: "iPhone17,1")
        #expect(a.sent == [
            "optOut",
            "register:app_version=2.2",
            "register:os_version=18.2",
            "register:device_model=iPhone17,1",
        ])
        #expect(!a.enabled)
    }

    /// Startup is silent either way: the user did not just decide anything.
    @Test func startingWithAnalyticsOnReportsNoOptIn() {
        let a = Recorder()
        AnalyticsInitializer(analytics: a)
            .start(enabled: true, appVersion: "2.2", osVersion: "18.2", deviceModel: "iPhone17,1")
        #expect(a.sent == [
            "optIn",
            "register:app_version=2.2",
            "register:os_version=18.2",
            "register:device_model=iPhone17,1",
        ])
        #expect(a.enabled)
        #expect(a.superProperties == [
            "app_version": .string("2.2"), "os_version": .string("18.2"), "device_model": .string("iPhone17,1"),
        ])
    }

    /// `restore` at launch and the Settings switch can run at once. Whatever order they land in,
    /// each one's hand-offs to the SDK stay together, and the SDK ends up agreeing with the flag.
    @Test func togglesFromManyThreadsNeverInterleaveTheirHandOffs() {
        let a = Recorder()
        DispatchQueue.concurrentPerform(iterations: 4000) { i in
            if i % 5 == 0 { a.restore(i % 2 == 0) } else { a.setEnabled(i % 2 == 0) }
        }

        let sent = a.sent
        for (i, entry) in sent.enumerated() {
            // An opt-out reports itself, then mutes the SDK.
            if entry == "capture:analytics_opt_out" {
                #expect(i + 1 < sent.count && sent[i + 1] == "optOut", "opt-out event at \(i) was not followed by optOut")
            }
            // An opt-in unmutes the SDK, then reports itself.
            if entry == "capture:analytics_opt_in" {
                #expect(i > 0 && sent[i - 1] == "optIn", "opt-in event at \(i) was not preceded by optIn")
            }
        }
        let lastWord = sent.last { $0 == "optIn" || $0 == "optOut" }
        #expect(lastWord == (a.enabled ? "optIn" : "optOut"))
    }
}
