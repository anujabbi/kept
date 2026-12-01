// Port of feature/onboarding/OnboardingScreenshotTest.kt.

import Testing
@testable import KeptFeatures

/// Onboarding in Daybreak (#132; `A1-Welcome`, `A10`–`A14`) at 412 × 915 pt, font scale 1.0 and 2.0:
/// the welcome screen, every step (permissions with the required permission missing and with all
/// granted) and the promise, each laid over its golden `app/src/test/screenshots/onboarding_*`.
/// Also checks every screen fits (`OnboardingShots.everyStateFits`).
///
/// What is left on the steps drawn as on Android is the edge of every letter and shape (the two
/// renderers smooth edges differently, and Android puts a whole number of pixels between two
/// lines of text), and at font 2.0 text a little wider than Android's, which moves a line break
/// in "How Sprig works". Three steps differ from their golden by design and are held only so they
/// do not drift: the sign-in step has "Sign in with Apple" over Google's button, the shutdown
/// sentence ends with the iPhone's words, and the exceptions and permissions steps are the
/// iPhone's pages (one note and Apple's picker; Screen Time, notifications and the camera).
@MainActor
struct OnboardingScreenshotTests {
    private let shots = OnboardingShots.wide

    @Test func welcome() throws { try shots.shot("welcome", 1, limit: 0.02) }
    @Test func welcomeFont2() throws { try shots.shot("welcome", 2, limit: 0.035) }
    @Test func habits() throws { try shots.shot("habits", 1, limit: 0.03) }
    @Test func habitsFont2() throws { try shots.shot("habits", 2, limit: 0.04) }
    @Test func promise() throws { try shots.shot("promise", 1, limit: 0.02) }
    @Test func promiseFont2() throws { try shots.shot("promise", 2, limit: 0.02) }
    @Test func habitsLimit() throws { try shots.shot("habits_limit", 1, limit: 0.035) }
    @Test func habitsLimitFont2() throws { try shots.shot("habits_limit", 2, limit: 0.045) }
    @Test func shutdown() throws { try shots.shot("shutdown", 1, limit: 0.04) }
    @Test func shutdownFont2() throws { try shots.shot("shutdown", 2, limit: 0.05) }
    @Test func lockWindow() throws { try shots.shot("lock_window", 1, limit: 0.04) }
    @Test func lockWindowFont2() throws { try shots.shot("lock_window", 2, limit: 0.05) }
    @Test func exceptions() throws { try shots.shot("exceptions", 1, limit: 0.09) }
    @Test func exceptionsFont2() throws { try shots.shot("exceptions", 2, limit: 0.13) }
    @Test func permissionsMissing() throws { try shots.shot("permissions_missing", 1, limit: 0.11) }
    @Test func permissionsMissingFont2() throws { try shots.shot("permissions_missing", 2, limit: 0.155) }
    @Test func permissionsAll() throws { try shots.shot("permissions_all", 1, limit: 0.065) }
    @Test func permissionsAllFont2() throws { try shots.shot("permissions_all", 2, limit: 0.115) }
    @Test func account() throws { try shots.shot("account", 1, limit: 0.08) }
    @Test func accountFont2() throws { try shots.shot("account", 2, limit: 0.10) }
    @Test func accountError() throws { try shots.shot("account_error", 1, limit: 0.08) }
    @Test func ready() throws { try shots.shot("ready", 1, limit: 0.035) }
    @Test func readyFont2() throws { try shots.shot("ready", 2, limit: 0.075) }
    @Test func readyWeekly() throws { try shots.shot("ready_weekly", 1, limit: 0.045) }
    @Test func readyWeeklyFont2() throws { try shots.shot("ready_weekly", 2, limit: 0.075) }

    @Test func everyStateFits() async throws { try await shots.everyStateFits() }
}
