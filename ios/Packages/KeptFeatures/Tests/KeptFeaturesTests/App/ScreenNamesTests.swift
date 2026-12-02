import KeptAnalytics
import Testing
@testable import KeptFeatures

/// Port of `ScreenNamesTest`. Every navigation destination reports a `$screen` (issue #10); the
/// list of routes is the enum's own, so adding a route without naming its screen fails here.
struct ScreenNamesTests {
    @Test func everyRouteExceptOnboardingHasAScreenName() {
        let unnamed = RoutePattern.allCases.filter { $0 != .onboarding && screenNameFor($0) == nil }
        #expect(unnamed == [], "routes with no $screen_name")
        #expect(RoutePattern.allCases.first != nil)
    }

    /// Onboarding reports one screen view per step instead; a second here would double every one.
    @Test func onboardingIsReportedByTheScreenItself() {
        #expect(screenNameFor(.onboarding) == nil)
    }

    /// The route pattern is what is matched, so no date or row id can ride along on a `$screen`:
    /// a filled route has no screen name of its own, only its pattern has.
    @Test func parameterisedRoutesAreMatchedAsPatternsNotAsFilledRoutes() {
        #expect(screenNameFor(.recap) == Screens.recap)
        #expect(screenNameFor(.reveal) == Screens.reveal)
        #expect(screenNameFor(Route.recap(date: "2026-09-13").pattern) == Screens.recap)
        #expect(screenNameFor(Route.reveal(galleryId: 7).pattern) == Screens.reveal)
    }

    @Test func anUnknownRouteIsNotReported() {
        #expect(screenNameFor(nil) == nil)
    }
}
