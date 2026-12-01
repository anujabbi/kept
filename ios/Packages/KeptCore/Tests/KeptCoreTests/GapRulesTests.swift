import Testing
@testable import KeptCore

/// Port of `GapRulesTest.kt`.
struct GapRulesTests {
    private let now = 1_700_000_000_000
    private func ago(_ millis: Int) -> Int { now - millis }

    private func input(
        lockShouldBeActive: Bool = true,
        lockPermissionsGranted: Bool = true,
        heartbeatMillis: Int? = nil,
        everHeartbeat: Bool = true,
        screenInUseAt: [Int] = [],
        lockedAppResumed: Bool = false,
        evidenceFrom: Int? = nil
    ) -> GapRules.Input {
        let heartbeat = heartbeatMillis ?? ago(30 * 60_000)
        return GapRules.Input(
            lockShouldBeActive: lockShouldBeActive,
            lockPermissionsGranted: lockPermissionsGranted,
            heartbeatMillis: heartbeat,
            nowMillis: now,
            everHeartbeat: everHeartbeat,
            screenInUseAtMillis: screenInUseAt,
            lockedAppResumedDuringWindow: lockedAppResumed,
            evidenceFromMillis: evidenceFrom ?? heartbeat
        )
    }

    @Test func aFreshHeartbeatMeansTheServiceIsAlive() {
        let v = GapRules.evaluate(input(heartbeatMillis: ago(45_000)))
        #expect(v == .serviceAlive)
        #expect(!v.isGap)
    }

    @Test func aStaleHeartbeatWithTheScreenOffAllAlongIsDozeNotAGap() {
        // The whole point of issue #2: the poll loop sleeps in deep Doze, so the heartbeat goes
        // stale while the phone sits on a desk. The user did nothing wrong.
        let v = GapRules.evaluate(input(heartbeatMillis: ago(3 * 60 * 60_000)))
        #expect(v == .dozeNotAGap)
        #expect(!v.isGap)
    }

    @Test func thePhoneBeingInUseEarlierInTheWindowIsAGap() {
        let v = GapRules.evaluate(input(screenInUseAt: [ago(20 * 60_000)]))
        #expect(v == .gapScreenOn)
        #expect(v.isGap)
    }

    @Test func wakingThePhoneInTheLastMinuteIsNotAGapOnItsOwn() {
        // Doze all night, the user picks the phone up, and that very wake is what let the watchdog
        // run. Counting it would mark the night unprotected for doing nothing.
        let v = GapRules.evaluate(
            input(heartbeatMillis: ago(8 * 60 * 60_000), screenInUseAt: [ago(5_000)])
        )
        #expect(v == .wokeAtEndNotAGap)
        #expect(!v.isGap)
        #expect(v.serviceLooksDead)
    }

    @Test func aWakeAtTheTailPlusAnEarlierUseIsStillAGap() {
        // Both stamps are inside the stale window (the heartbeat is 30 minutes old); the earlier
        // one is what makes this a gap rather than a wake.
        let v = GapRules.evaluate(input(screenInUseAt: [ago(20 * 60_000), ago(2_000)]))
        #expect(v == .gapScreenOn)
    }

    @Test func aLockedAppResumedAtTheTailIsAGapEvenThoughTheWakeIsNot() {
        // The usage events are the stronger signal: something the lock covers got in front of the
        // user unprotected, whenever it happened.
        let v = GapRules.evaluate(input(screenInUseAt: [ago(3_000)], lockedAppResumed: true))
        #expect(v == .gapLockedAppUsed)
        #expect(v.isGap)
    }

    @Test func nothingIsAGapOutsideALockWindow() {
        let v = GapRules.evaluate(input(lockShouldBeActive: false, screenInUseAt: [ago(600_000)], lockedAppResumed: true))
        #expect(v == .lockNotDue)
        #expect(!v.isGap)
        #expect(!v.serviceLooksDead)
    }

    @Test func aMissingLockPermissionIsItsOwnVerdictNotAGapAndNotARestart() {
        // The service is running and records that gap itself from inside tick; the watchdog must
        // not write a second overlapping one, nor restart a service that never stopped.
        let v = GapRules.evaluate(input(lockPermissionsGranted: false, screenInUseAt: [ago(600_000)], lockedAppResumed: true))
        #expect(v == .permissionMissing)
        #expect(!v.isGap)
        #expect(!v.serviceLooksDead)
    }

    @Test func aDeviceThatHasNeverHeartbeatIsNotAGap() {
        // Fresh install, service has not run once yet: there is no window to judge.
        let v = GapRules.evaluate(input(everHeartbeat: false, screenInUseAt: [ago(600_000)]))
        #expect(v == .noHeartbeatYet)
        #expect(!v.isGap)
    }

    @Test func theStaleThresholdIsTwoMinutesAndTheBoundaryIsNotStale() {
        #expect(GapRules.staleAfterMillis == 2 * 60_000)
        // Use inside the stale window and old enough not to be the wake that triggered the check.
        let use = [ago(90_000)]
        #expect(!GapRules.evaluate(input(heartbeatMillis: ago(GapRules.staleAfterMillis), screenInUseAt: use)).isGap)
        #expect(GapRules.evaluate(input(heartbeatMillis: ago(GapRules.staleAfterMillis + 1), screenInUseAt: use)).isGap)
    }

    @Test func theWakeTailIsAMinuteAndTheBoundaryCountsAsEarlierUse() {
        #expect(GapRules.wakeTailMillis == 60_000)
        #expect(GapRules.evaluate(input(screenInUseAt: [ago(GapRules.wakeTailMillis)])).isGap)
        #expect(!GapRules.evaluate(input(screenInUseAt: [ago(GapRules.wakeTailMillis - 1)])).isGap)
    }

    @Test func useFromBeforeTheWindowBeingJudgedIsNotEvidence() {
        // The night the watchdog cannot see: last night's window closed at 23:00, the service
        // stopped, the phone was used until 01:00, and this morning's window opened at 07:00. A
        // watchdog run at 07:30 still sees a heartbeat from 23:00 and usage events from 01:00,
        // which belong to a window that is over, not to today (issue #2).
        let windowStart = ago(30 * 60_000)
        let v = GapRules.evaluate(
            input(
                heartbeatMillis: ago(8 * 60 * 60_000),
                screenInUseAt: [ago(6 * 60 * 60_000)],
                evidenceFrom: windowStart
            )
        )
        #expect(v == .dozeNotAGap)
        #expect(!v.isGap)
        // Still worth restarting: the service really is not running.
        #expect(v.serviceLooksDead)
    }

    @Test func useInsideTheClampedWindowIsStillAGap() {
        let windowStart = ago(30 * 60_000)
        let v = GapRules.evaluate(
            input(
                heartbeatMillis: ago(8 * 60 * 60_000),
                screenInUseAt: [ago(6 * 60 * 60_000), ago(20 * 60_000)],
                evidenceFrom: windowStart
            )
        )
        #expect(v == .gapScreenOn)
    }

    @Test func theClampNeverMovesTheFloorEarlierThanTheHeartbeat() {
        // A window that opened before the service last checked in: the heartbeat still wins, so
        // the minutes the lock *was* being enforced cannot be blamed on it.
        let v = GapRules.evaluate(
            input(
                heartbeatMillis: ago(10 * 60_000),
                screenInUseAt: [ago(3 * 60 * 60_000)],
                evidenceFrom: ago(5 * 60 * 60_000)
            )
        )
        #expect(v == .dozeNotAGap)
    }

    @Test func anEventStampedAfterNowIsIgnored() {
        // Probe queries are inclusive at the edges and an OEM can stamp an event a moment late.
        let v = GapRules.evaluate(input(screenInUseAt: [now + 5_000]))
        #expect(v == .dozeNotAGap)
    }

    @Test func everyGapVerdictCarriesCopyForTheRecordAndTheNotification() {
        for verdict in GapRules.Verdict.allCases where verdict.isGap {
            #expect(!verdict.reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    @Test func aStaleHeartbeatIsWorthARestartWhetherOrNotItIsAGap() {
        #expect(GapRules.evaluate(input()).serviceLooksDead)
        #expect(GapRules.evaluate(input(screenInUseAt: [ago(600_000)])).serviceLooksDead)
        #expect(!GapRules.evaluate(input(heartbeatMillis: ago(1_000))).serviceLooksDead)
    }
}
