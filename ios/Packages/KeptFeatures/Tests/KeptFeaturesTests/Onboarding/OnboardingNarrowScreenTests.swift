// Port of feature/onboarding/OnboardingNarrowScreenTest.kt.

import Testing
@testable import KeptFeatures

/// Onboarding in Daybreak (#132; `A1-Welcome`, `A10`–`A14`) at 360 × 640 pt, font scale 1.0 and 2.0:
/// the welcome screen, every step (permissions with the required permission missing) and the
/// promise, each laid over its golden `app/src/test/screenshots/onboarding_360_*`. Also checks
/// every screen fits (`OnboardingShots.everyStateFits`). What differs from a golden, and why, is
/// in `OnboardingScreenshotTests`. On this screen at font 2.0 two more things differ, both in
/// parts onboarding only places: the how-often chip and the promise's days blank break
/// "4 days a week" inside its last word, where Android keeps the line and drops the chevron.
@MainActor
struct OnboardingNarrowScreenTests {
    private let shots = OnboardingShots.narrow

    @Test func welcome() throws { try shots.shot("welcome", 1, limit: 0.035) }
    @Test func welcomeFont2() throws { try shots.shot("welcome", 2, limit: 0.045) }
    @Test func habits() throws { try shots.shot("habits", 1, limit: 0.04) }
    @Test func habitsFont2() throws { try shots.shot("habits", 2, limit: 0.09) }
    @Test func promise() throws { try shots.shot("promise", 1, limit: 0.03) }
    @Test func promiseFont2() throws { try shots.shot("promise", 2, limit: 0.16) }
    @Test func habitsLimit() throws { try shots.shot("habits_limit", 1, limit: 0.045) }
    @Test func habitsLimitFont2() throws { try shots.shot("habits_limit", 2, limit: 0.08) }
    @Test func shutdown() throws { try shots.shot("shutdown", 1, limit: 0.04) }
    @Test func shutdownFont2() throws { try shots.shot("shutdown", 2, limit: 0.04) }
    @Test func lockWindow() throws { try shots.shot("lock_window", 1, limit: 0.055) }
    @Test func lockWindowFont2() throws { try shots.shot("lock_window", 2, limit: 0.065) }
    @Test func exceptions() throws { try shots.shot("exceptions", 1, limit: 0.095) }
    @Test func exceptionsFont2() throws { try shots.shot("exceptions", 2, limit: 0.095) }
    @Test func permissionsMissing() throws { try shots.shot("permissions_missing", 1, limit: 0.135) }
    @Test func permissionsMissingFont2() throws { try shots.shot("permissions_missing", 2, limit: 0.095) }
    @Test func accountErrorFont2() throws { try shots.shot("account_error", 2, limit: 0.15) }
    @Test func ready() throws { try shots.shot("ready", 1, limit: 0.055) }
    @Test func readyFont2() throws { try shots.shot("ready", 2, limit: 0.055) }
    @Test func readyWeeklyFont2() throws { try shots.shot("ready_weekly", 2, limit: 0.055) }

    @Test func everyStateFits() async throws { try await shots.everyStateFits() }
}
