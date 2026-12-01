// Port of feature/home/HomeMidScreenTest.kt.

import Testing
@testable import KeptFeatures

/// Home at the design's own width, 390 × 844pt.
@MainActor
struct HomeMidScreenTests {
    @Test func sprigSitsBehindTheHill() throws {
        try assertSprigSitsBehindHill(screen: .mid)
    }

    @Test func sprigNeverOverlapsTheHeadlineBlock() throws {
        try assertSprigClearsText(screen: .mid)
    }
}
