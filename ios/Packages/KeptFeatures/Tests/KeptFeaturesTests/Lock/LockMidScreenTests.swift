import CoreGraphics
import KeptCore
import Testing
@testable import KeptFeatures

/// The lock screen at the design's own width, 390 × 844, where Sprig is 168.
@MainActor
struct LockMidScreenTests {
    @Test func everyStateFits() throws {
        #expect(LockGeometry(LockFixtures.state(2, 0), size: CGSize(width: 390, height: 844), fontScale: 1).frame.sprigDp == 168)
        try expectLockFits(width: 390, height: 844)
    }
}
