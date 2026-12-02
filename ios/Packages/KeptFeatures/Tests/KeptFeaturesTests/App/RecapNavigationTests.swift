import Testing
@testable import KeptFeatures

/// Port of `RecapNavigationTest`. "See my Sprigs" leaves the recap for the Sprig tab (QA on #129):
/// the recap is never kept in the tab it was opened from, so the next tap on Today shows Home
/// alone, and Back from the Sprig tab goes to Home.
@MainActor
struct RecapNavigationTests {
    @Test func seeMySprigsLeavesTheRecapForTheSprigTab() {
        let nav = AppNavigator()
        nav.navigate(.recap(date: "2026-11-20"))
        #expect(nav.stack == [.home, .recap])
        nav.leaveRecapForSprigs()
        #expect(nav.stack == [.home, .gallery])
        nav.popBackStack()
        #expect(nav.stack == [.home], "Back from the Sprig tab goes Home")
    }

    @Test func theTodayTabDoesNotBringTheRecapBack() {
        let nav = AppNavigator()
        nav.navigate(.recap(date: "2026-11-20"))
        nav.leaveRecapForSprigs()
        nav.openTab(.today)
        #expect(nav.stack == [.home])
        nav.openTab(.settings)
        nav.openTab(.today)
        #expect(nav.stack == [.home])
    }

    @Test func fromARecapOpenedInSettingsHistory() {
        let nav = AppNavigator()
        nav.openTab(.settings)
        nav.navigate(.recap(date: "2026-11-20"))
        nav.leaveRecapForSprigs()
        #expect(nav.stack == [.home, .gallery])
        nav.openTab(.settings)
        #expect(nav.stack == [.home, .settings], "Settings comes back without the recap")
        nav.openTab(.today)
        #expect(nav.stack == [.home])
    }

    // The guards KeptApp.kt puts around navigation (not in the Android test file).

    @Test func aDoubleTapOpensOnePage() {
        let nav = AppNavigator()
        nav.openTab(.settings)
        nav.navigateFrom(from: .settings, to: .promises)
        nav.navigateFrom(from: .settings, to: .promises)
        #expect(nav.stack == [.home, .settings, .promises])
        nav.popFrom(.promises)
        nav.popFrom(.promises)
        #expect(nav.stack == [.home, .settings])
        #expect(nav.showBar)
    }

    @Test func aNotificationRouteLandsWhereAndroidLandsIt() {
        let nav = AppNavigator()
        nav.navigate(.history)
        nav.open(pendingRoute: "recap")
        #expect(nav.stack == [.home])
        nav.open(pendingRoute: "settings")
        #expect(nav.stack == [.home, .settings])
        nav.open(pendingRoute: "locked")
        #expect(nav.lockedShown)
        nav.open(pendingRoute: "home")
        #expect(nav.stack == [.home])
    }
}
