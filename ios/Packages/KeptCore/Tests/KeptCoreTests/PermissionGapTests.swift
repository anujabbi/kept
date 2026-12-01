import Testing
@testable import KeptCore

/// Port of `PermissionGapTest.kt`. The watcher service's permission-off gap, tick by tick (issue
/// #164, PR #170 review).
///
/// A gap is timed only while the daily habit lock should be holding with a lock permission off.
/// Night lockdown keeps the lock "active" past the daily lock's end, and must neither stretch a
/// gap that began under the daily lock nor start one of its own.
struct PermissionGapTests {
    private typealias Tick = (now: Int, daily: Bool, granted: Bool)

    private let min = 60_000

    /// Runs ticks in order and returns the gaps recorded plus the gap still open at the end.
    private func run(_ ticks: Tick...) -> (closed: [PermissionGap.Closed], open: Int?) {
        var open: Int?
        var closed: [PermissionGap.Closed] = []
        for (now, daily, granted) in ticks {
            let step = PermissionGap.step(openSince: open, dailyLockActive: daily, permissionsGranted: granted, now: now)
            if let gap = step.closed { closed.append(gap) }
            open = step.openSince
        }
        return (closed, open)
    }

    private func tick(_ minute: Int, daily: Bool, granted: Bool) -> Tick { (minute * min, daily, granted) }

    @Test func aGapOpensWhenAPermissionGoesOffUnderTheDailyLockAndClosesWhenItReturns() {
        let (closed, open) = run(
            tick(0, daily: true, granted: true),
            tick(1, daily: true, granted: false),
            tick(2, daily: true, granted: false),
            tick(5, daily: true, granted: true)
        )
        #expect(closed == [PermissionGap.Closed(startMillis: 1 * min, endMillis: 5 * min)])
        #expect(open == nil)
    }

    @Test func aGapThatBeganUnderTheDailyLockClosesWhenTheDailyLockEndsThoughNightHoldsAndThePermissionIsStillOff() {
        // Daily window ends at minute 10 (23:00); night lockdown holds from there; usage access
        // went off at minute 0 (22:50) and comes back at minute 460 (06:30).
        let (closed, open) = run(
            tick(0, daily: true, granted: false),
            tick(9, daily: true, granted: false),
            tick(10, daily: false, granted: false),
            tick(11, daily: false, granted: false),
            tick(300, daily: false, granted: false),
            tick(460, daily: false, granted: true),
            tick(461, daily: false, granted: true)
        )
        #expect(closed == [PermissionGap.Closed(startMillis: 0, endMillis: 10 * min)], "one gap, closed at the daily lock's end")
        #expect(open == nil)
    }

    @Test func nothingIsRecordedForAPermissionThatIsOffOnlyWhileNightLockdownHolds() {
        let (closed, open) = run(
            tick(0, daily: false, granted: true),
            tick(1, daily: false, granted: false),
            tick(200, daily: false, granted: false),
            tick(201, daily: false, granted: true)
        )
        #expect(closed == [])
        #expect(open == nil)
    }

    @Test func aFreshGapStartsWhenTheDailyLockComesBackWithThePermissionStillOff() {
        let (closed, open) = run(
            tick(0, daily: true, granted: false),
            tick(10, daily: false, granted: false),
            tick(100, daily: false, granted: false),
            tick(600, daily: true, granted: false),
            tick(601, daily: true, granted: false),
            tick(630, daily: true, granted: true)
        )
        #expect(
            closed == [
                PermissionGap.Closed(startMillis: 0, endMillis: 10 * min),
                PermissionGap.Closed(startMillis: 600 * min, endMillis: 630 * min),
            ]
        )
        #expect(open == nil)
    }
}
