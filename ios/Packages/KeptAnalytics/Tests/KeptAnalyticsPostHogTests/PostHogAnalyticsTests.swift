import Foundation
import KeptAnalytics
import PostHog
import Testing
@testable import KeptAnalyticsPostHog

/// The SDK configuration KEPT hands to PostHog, read back. New here: on Android it is set in
/// `KeptApplication` and has no test.
///
/// Nothing in this file sets the SDK up, so nothing is sent: a configuration is only built and
/// inspected, and the one `start` below is given no token.
struct PostHogAnalyticsTests {

    /// Not a real token; it is never given to the SDK.
    private let token = "phc_test"
    private let host = "https://eu.example.com"

    private func config(enabled: Bool = true, debug: Bool = false) throws -> PostHogConfig {
        try #require(PostHogAnalytics.config(projectToken: token, host: host, enabled: enabled, debug: debug))
    }

    @Test func aBlankTokenOrHostLeavesTheSdkAlone() {
        #expect(PostHogAnalytics.config(projectToken: nil, host: host, enabled: true, debug: false) == nil)
        #expect(PostHogAnalytics.config(projectToken: "", host: host, enabled: true, debug: false) == nil)
        #expect(PostHogAnalytics.config(projectToken: "  \n", host: host, enabled: true, debug: false) == nil)
        #expect(PostHogAnalytics.config(projectToken: token, host: nil, enabled: true, debug: false) == nil)
        #expect(PostHogAnalytics.config(projectToken: token, host: "", enabled: true, debug: false) == nil)
        #expect(PostHogAnalytics.config(projectToken: token, host: " \t", enabled: true, debug: false) == nil)
    }

    @Test func theTokenAndHostReachTheSdkTrimmed() throws {
        let config = try #require(
            PostHogAnalytics.config(projectToken: " phc_test ", host: "https://eu.example.com\n", enabled: true, debug: false)
        )
        #expect(config.projectToken == "phc_test")
        #expect(config.host == URL(string: "https://eu.example.com"))
    }

    /// What `KeptApplication` sets on Android: replay off, surveys on, screen views by hand, error
    /// autocapture on, SDK logging in a debug build only.
    @Test func theConfigurationIsTheAndroidOne() throws {
        let config = try config()
        #expect(config.errorTrackingConfig.autoCapture)
        #expect(!config.captureScreenViews)
        #expect(!config.debug)
        #expect(try self.config(debug: true).debug)
        #if os(iOS)
            #expect(!config.sessionReplay)
            #expect(config.surveys)
        #endif
    }

    /// Nothing the SDK would capture by itself may carry what is on the screen: a habit's title,
    /// an app's name.
    @Test func theSdkCapturesNoTapsAndNoNotifications() throws {
        let config = try config()
        #expect(!config.capturePushNotificationSubscriptions)
        #expect(!config.capturePushNotificationOpened)
        #if os(iOS)
            #expect(!config.captureElementInteractions)
            #expect(!config.captureSwiftUIElementInteractions)
            #expect(!config.captureAutocaptureElementText)
            #expect(!config.rageClickConfig.enabled)
        #endif
    }

    /// The stored opt-out is in the configuration itself, so the SDK is muted from its first line.
    @Test func theSdkStartsMutedWhenTheStoredPreferenceIsOff() throws {
        #expect(try config(enabled: false).optOut)
        #expect(try !config(enabled: true).optOut)
    }

    /// A checkout with no `.env`: the gate still works, and the SDK is never set up, so there is
    /// nowhere for an event to go.
    @Test func withoutATokenTheGateStillAppliesThePreference() {
        let analytics = PostHogAnalytics.start(
            projectToken: nil, host: nil, enabled: false,
            appVersion: "2.2", osVersion: "18.2", deviceModel: "iPhone17,1"
        )
        #expect(!analytics.enabled)

        analytics.setEnabled(true)
        analytics.capture(event: AnalyticsEvents.habitRemoved)
        analytics.screen(name: Screens.home, properties: [AnalyticsProperties.onboardingStep: 1])
        #expect(analytics.enabled)
        // The SDK answers "opted out" for as long as it has not been set up.
        #expect(PostHogSDK.shared.isOptOut())
    }

    /// KEPT never calls `identify`, and never links one identity to another.
    @Test func nothingInThisPackageIdentifiesTheUser() throws {
        // …/KeptAnalytics/Tests/KeptAnalyticsPostHogTests/<this file>
        var sources = URL(fileURLWithPath: #filePath)
        for _ in 0..<3 {
            sources.deleteLastPathComponent()
        }
        sources.appendPathComponent("Sources")
        let walker = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))

        var scanned = 0
        var offenders: [String] = []
        for case let file as URL in walker where file.pathExtension == "swift" {
            scanned += 1
            let text = try String(contentsOf: file, encoding: .utf8)
            if text.contains(#/\.\s*(?:identify|alias)\s*\(/#) {
                offenders.append(file.lastPathComponent)
            }
        }
        #expect(offenders.isEmpty, "the SDK's identify or alias is called in: \(offenders)")
        // Guards the guard: both targets were read.
        #expect(scanned >= 5)
    }
}
