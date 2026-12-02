import Testing
@testable import KeptFeatures

/// What is the Locked screen's own and has no Android test: which surface is up, and the swipe
/// that stands in for Android's Back.
struct LockedScreenTests {
    @Test func theBreakPageCoversEverythingAndTheMomentWaitsForTheOpenState() {
        #expect(LockedSurface.of(breaking: false, momentUp: false, finishing: false, open: false) == .lock)
        #expect(LockedSurface.of(breaking: false, momentUp: false, finishing: false, open: true) == .lock)
        // The last tick is on its way: the locked face stays until the screen would turn gold.
        #expect(LockedSurface.of(breaking: false, momentUp: false, finishing: true, open: false) == .lock)
        #expect(LockedSurface.of(breaking: false, momentUp: false, finishing: true, open: true) == .moment)
        #expect(LockedSurface.of(breaking: false, momentUp: true, finishing: false, open: true) == .moment)
        #expect(LockedSurface.of(breaking: false, momentUp: true, finishing: false, open: false) == .lock)
        for momentUp in [false, true] {
            for open in [false, true] {
                #expect(LockedSurface.of(breaking: true, momentUp: momentUp, finishing: momentUp, open: open) == .breakPage)
            }
        }
    }

    @Test func aSwipeFromTheLeftEdgeIsBack() {
        #expect(BackSwipe.isBack(startX: 6, dx: 120, dy: 10))
        #expect(BackSwipe.isBack(startX: 28, dx: 72, dy: -40))
        #expect(!BackSwipe.isBack(startX: 60, dx: 200, dy: 0), "begun away from the edge")
        #expect(!BackSwipe.isBack(startX: 6, dx: 40, dy: 0), "too short")
        #expect(!BackSwipe.isBack(startX: 6, dx: 90, dy: 140), "a scroll that drifted")
        #expect(!BackSwipe.isBack(startX: 6, dx: -90, dy: 0), "to the left")
    }
}
