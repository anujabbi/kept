import Testing
@testable import KeptCore

/// Port of `WatchdogNightTest.kt`. The watchdog during night lockdown (issue #164, story #168). The
/// Android `WatchdogWorker` hands `GapRules` the combined lock (does the service need to be
/// running?) and the daily habit lock (can a dead service be a protection gap?), both from
/// `LockPolicy`. Its two actions follow the verdict: `serviceLooksDead` requests the restart,
/// `isGap` records the gap against today.
struct WatchdogNightTests {
    private let now = 1_700_000_000_000
    private func ago(_ millis: Int) -> Int { now - millis }

    /// 23:00 to 07:00 night lockdown beside the default 7:00 am to 9:00 pm daily window.
    private func snapshot(habitsIncomplete: Bool) -> LockPolicy.Snapshot {
        LockPolicy.Snapshot(
            lockFromMinute: 7 * 60, dueMinute: 21 * 60, habitsIncomplete: habitsIncomplete, breakActiveUntil: nil,
            hardAllowlist: [], userExceptions: [], launchable: nil,
            nightEnabled: true, nightFromMinute: 23 * 60, nightUntilMinute: 7 * 60
        )
    }

    /// What the watchdog builds: a heartbeat 30 minutes stale, with the usage evidence given.
    private func input(_ at: LocalTime, _ s: LockPolicy.Snapshot, inUseAt: [Int], lockedAppResumed: Bool) -> GapRules.Input {
        GapRules.Input(
            lockShouldBeActive: LockPolicy.isLockActive(now: Instant.ofEpochMilli(now), localTime: at, s: s),
            lockPermissionsGranted: true,
            heartbeatMillis: ago(30 * 60_000),
            nowMillis: now,
            everHeartbeat: true,
            screenInUseAtMillis: inUseAt,
            lockedAppResumedDuringWindow: lockedAppResumed,
            dailyLockActive: LockPolicy.isDailyLockActive(now: Instant.ofEpochMilli(now), localTime: at, s: s)
        )
    }

    @Test func aStaleHeartbeatWithPhoneUseInsideTheNightWindowOnlyRecordsNoGapAndStillRestartsTheService() {
        // 2 am, habits unfinished but the daily window closed at 9 pm: only night lockdown holds.
        let i = input(LocalTime.of(2, 0), snapshot(habitsIncomplete: true), inUseAt: [ago(20 * 60_000)], lockedAppResumed: true)
        #expect(i.lockShouldBeActive, "the service is needed")
        #expect(!i.dailyLockActive)
        let v = GapRules.evaluate(i)
        #expect(v == .nightOnlyNotAGap)
        #expect(!v.isGap, "no protection gap is recorded")
        #expect(v.serviceLooksDead, "the restart is still requested")
    }

    @Test func aStaleHeartbeatWhileTheDailyLockIsActiveStillRecordsTheGap() {
        let i = input(LocalTime.of(12, 0), snapshot(habitsIncomplete: true), inUseAt: [ago(20 * 60_000)], lockedAppResumed: false)
        #expect(i.dailyLockActive)
        let v = GapRules.evaluate(i)
        #expect(v == .gapScreenOn)
        #expect(v.isGap)
        #expect(v.serviceLooksDead)
        #expect(GapRules.evaluate(copy(i) { $0.lockedAppResumedDuringWindow = true }) == .gapLockedAppUsed)
    }

    @Test func whileBothLocksHoldTheDailyLockStillDecidesTheGap() {
        // A daily window that wraps midnight and overlaps the night window, habits undone.
        let s = copy(snapshot(habitsIncomplete: true)) {
            $0.lockFromMinute = 20 * 60
            $0.dueMinute = 8 * 60
        }
        let v = GapRules.evaluate(input(LocalTime.of(2, 0), s, inUseAt: [ago(20 * 60_000)], lockedAppResumed: false))
        #expect(v.isGap)
    }

    @Test func aLiveServiceDuringNightLockdownIsLeftAlone() {
        let i = copy(input(LocalTime.of(2, 0), snapshot(habitsIncomplete: false), inUseAt: [], lockedAppResumed: false)) {
            $0.heartbeatMillis = ago(45_000)
        }
        let v = GapRules.evaluate(i)
        #expect(v == .serviceAlive)
        #expect(!v.serviceLooksDead)
    }
}
