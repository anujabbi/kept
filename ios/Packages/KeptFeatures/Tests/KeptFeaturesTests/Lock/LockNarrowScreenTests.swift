import KeptCore
import Testing
@testable import KeptFeatures

/// The lock screen in Daybreak (`A3-Lock.dc.html`) at 360 × 640, a small phone, font scale 1.0
/// and 2.0: the issue's states 0/2, 2/2 (open) and 2/10, plus 10/10, each held to its Android
/// golden (`app/src/test/screenshots/lock_360_*`).
@MainActor
struct LockNarrowScreenTests {
    nonisolated static let cases = [
        LockScreenshotTests.Case(golden: "lock_360_0of2_font1.0", total: 2, done: 0),
        LockScreenshotTests.Case(golden: "lock_360_2of2_open_font1.0", total: 2, done: 2),
        LockScreenshotTests.Case(golden: "lock_360_2of10_font2.0", total: 10, done: 2),
        LockScreenshotTests.Case(golden: "lock_360_10of10_open_font2.0", total: 10, done: 10),
    ]

    @Test(arguments: cases)
    func matchesTheAndroidGolden(_ c: LockScreenshotTests.Case) throws {
        try LockScreenshotTests.check(c.golden, LockFixtures.state(c.total, c.done, late: c.late))
    }

    @Test func everyStateFits() throws {
        try expectLockFits(width: 360, height: 640)
    }

    @Test func appNamesNeverBreakInsideAWord() {
        expectHeadlinesWhole(width: 360, height: 640)
    }
}
