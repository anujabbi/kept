// Port of core/analytics/AnalyticsInitializer.kt.

/// Brings analytics up at startup (issue #10): applies the stored opt-out and registers the super
/// properties that never change while the app runs.
///
/// Super properties ride along with every event, so a question like "do people with three habits
/// break the lock more often?" needs no join. They persist across sessions, which is also why the
/// two that move have to be refreshed: a stale `streak` would be attached to events for weeks. The
/// app keeps those up to date itself, for the life of the process, by registering
/// `AnalyticsProperties.habitCount` and `AnalyticsProperties.streak` each time the value changes.
///
/// This half touches no SDK. `PostHogAnalytics.start` in KeptAnalyticsPostHog sets the SDK up and
/// then runs it.
public struct AnalyticsInitializer: Sendable {
    private let analytics: any Analytics

    public init(analytics: any Analytics) {
        self.analytics = analytics
    }

    /// `enabled` is "Send anonymous usage data" as stored in Settings.
    public func start(enabled: Bool, appVersion: String, osVersion: String, deviceModel: String) {
        // The opt-out has to land before anything else is sent, so it is applied first and the
        // rest of the work happens after.
        analytics.restore(enabled)

        analytics.register(key: AnalyticsProperties.appVersion, value: appVersion)
        analytics.register(key: AnalyticsProperties.osVersion, value: osVersion)
        analytics.register(key: AnalyticsProperties.deviceModel, value: deviceModel)
    }
}
