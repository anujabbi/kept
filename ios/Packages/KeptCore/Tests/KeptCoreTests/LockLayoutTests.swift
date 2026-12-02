import Testing
@testable import KeptCore

/// Port of `LockLayoutTest.kt`. The lock screen's rules (spec, Lock; issue #127).
///
/// `lock ramp index is round(done over total times 4)` is not here: it tests `core.ui.SkyRamp`,
/// which is not part of the domain layer (it works on Compose colours).
struct LockLayoutTests {
    @Test func anUnknownLabelFallsBackToThisApp() {
        #expect(LockCopy.appName("") == "This app")
        #expect(LockCopy.appName("  ") == "This app")
        #expect(LockCopy.appName(nil) == "This app")
        #expect(LockCopy.appName(" Instagram ") == "Instagram")
    }

    @Test func sprigGuardsWhileLockedAndCheersWhenOpen() {
        #expect(LockCopy.pose(false) == .guard)
        #expect(LockCopy.pose(true) == .cheer)
    }

    @Test func sprigStandsWhereTheDesignPutsItAndKeepsItsDistanceToTheCrest() {
        #expect(LockSprig.crestDp(200) == 232)
        #expect(LockSprig.topDp(crestDp: 232, open: false) == 116)
        #expect(LockSprig.topDp(crestDp: 232, open: true) == 80)
        // A taller headline block moves the crest, and Sprig with it.
        #expect(LockSprig.crestDp(250) == 262)
        #expect(LockSprig.topDp(crestDp: 262, open: false) == 146)
        // A smaller Sprig keeps the design's bottom edge.
        #expect(LockSprig.topDp(crestDp: 232, open: false, sprigDp: 150) + 150 == 116 + 180)
    }
}
