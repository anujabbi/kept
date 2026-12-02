// Port of core/analytics/PostHogAnalytics.kt, and of `setUpPostHog` in KeptApplication.kt.

import Foundation
import KeptAnalytics
import OSLog
import PostHog

/// `Analytics` on top of the PostHog iOS SDK.
///
/// The SDK is set up by `start`, and only when the build has a project token and a host. Every
/// call below is safe when it was not (it is dropped by the SDK's own "not set up" check), which
/// is what lets a checkout with no `.env` run the real graph and report nothing.
///
/// Nothing here, and nothing anywhere in KEPT, calls the SDK's `identify`: the distinct ID stays
/// the random anonymous one the SDK made up.
public final class PostHogAnalytics: Analytics {

    private struct Sink: AnalyticsSink {
        func sendCapture(event: String, properties: [String: any AnalyticsValue]) {
            PostHogSDK.shared.capture(event, properties: properties.isEmpty ? nil : properties.mapValues(\.sdkValue))
        }

        func sendScreen(name: String, properties: [String: any AnalyticsValue]) {
            PostHogSDK.shared.screen(name, properties: properties.isEmpty ? nil : properties.mapValues(\.sdkValue))
        }

        func sendRegister(key: String, value: any AnalyticsValue) {
            PostHogSDK.shared.register([key: value.sdkValue])
        }

        func sendOptOut() {
            PostHogSDK.shared.optOut()
        }

        func sendOptIn() {
            PostHogSDK.shared.optIn()
        }
    }

    private let gated = GatedAnalytics(Sink())

    /// One per process, made by `start`: the SDK behind it is a singleton, and a second gate in
    /// front of it could disagree with the first about whether the user said no.
    init() {}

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

extension PostHogAnalytics {

    /// Brings analytics up at launch: sets the SDK up, applies the stored opt-out and registers the
    /// super properties. Call it once, before anything is captured, and keep what it returns.
    ///
    /// - Parameters:
    ///   - projectToken: `POSTHOG_PROJECT_TOKEN`. Nil or blank leaves the SDK alone.
    ///   - host: `POSTHOG_HOST`. Nil or blank leaves the SDK alone.
    ///   - enabled: "Send anonymous usage data" as stored in Settings.
    ///   - appVersion: the `app_version` super property.
    ///   - osVersion: the `os_version` super property.
    ///   - deviceModel: the `device_model` super property.
    @discardableResult
    public static func start(
        projectToken: String?,
        host: String?,
        enabled: Bool,
        appVersion: String,
        osVersion: String,
        deviceModel: String
    ) -> PostHogAnalytics {
        #if DEBUG
            let debug = true
        #else
            let debug = false
        #endif
        if let config = config(projectToken: projectToken, host: host, enabled: enabled, debug: debug) {
            PostHogSDK.shared.setup(config)
        }
        // Runs even when the SDK was not set up: the stored opt-out and the super properties are
        // the wrapper's own state, and every capture behind them is dropped harmlessly.
        let analytics = PostHogAnalytics()
        AnalyticsInitializer(analytics: analytics)
            .start(enabled: enabled, appVersion: appVersion, osVersion: osVersion, deviceModel: deviceModel)
        return analytics
    }

    /// The SDK configuration, or nil when the build has no project token or no host.
    static func config(projectToken: String?, host: String?, enabled: Bool, debug: Bool) -> PostHogConfig? {
        let projectToken = projectToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let host = host?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        // A missing token is a warning, never a crash. The wrapper drops every capture when the
        // SDK was never set up, so the only consequence is silence in the dashboard, and a fresh
        // clone with no `.env` still launches.
        let log = Logger(subsystem: "com.zenai.kept.ios", category: "analytics")
        if projectToken.isEmpty {
            log.warning("POSTHOG_PROJECT_TOKEN is not configured; analytics are disabled for this build")
            return nil
        }
        if host.isEmpty {
            log.warning("POSTHOG_HOST is not configured; analytics are disabled for this build")
            return nil
        }

        let config = PostHogConfig(projectToken: projectToken, host: host)
        // The SDK starts muted when the stored preference is off, so what it captures by itself at
        // setup ("Application Opened") cannot get out before `restore` has run.
        config.optOut = !enabled
        config.errorTrackingConfig.autoCapture = true
        // Screen views are captured by hand, with the names in `Screens`, so that the lock, the
        // break screen and the celebration are named too. Autocapture would report view
        // controller class names.
        config.captureScreenViews = false
        // KEPT sends no remote notifications, so there is no device token to register with
        // PostHog and no PostHog push to count the opens of. Off, so the SDK does not put itself
        // in front of the notification delegate the reminder buttons depend on. A tap on a
        // reminder is reported by hand, as `reminder_action_tapped`.
        config.capturePushNotificationSubscriptions = false
        config.capturePushNotificationOpened = false
        #if os(iOS)
            // KEPT is a lock over other people's apps and a camera proof flow. Recording any of
            // that would be a betrayal of what the app is for, so replay is off explicitly rather
            // than by default (issue #10).
            config.sessionReplay = false
            // Surveys are authored in the PostHog dashboard; the app only has to be willing to
            // show one. Popover surveys appear on their own for users matching the display
            // conditions.
            config.surveys = true
            // The SDK's tap capture sends the text of what was tapped, and on a KEPT screen that
            // is a habit title or an app's name. Rage-click capture is on by default in this SDK
            // (the Android app's configuration has no such switch to turn), so every form of it is
            // turned off here by name.
            config.captureElementInteractions = false
            config.captureSwiftUIElementInteractions = false
            config.captureAutocaptureElementText = false
            config.rageClickConfig.enabled = false
        #endif
        config.debug = debug
        return config
    }
}

extension AnalyticsValue {
    /// The value as the SDK takes it: a `Bool`, an `Int` or a `String` and nothing else.
    fileprivate var sdkValue: Any {
        switch analyticsScalar {
        case let .bool(value): value
        case let .int(value): value
        case let .string(value): value
        }
    }
}
