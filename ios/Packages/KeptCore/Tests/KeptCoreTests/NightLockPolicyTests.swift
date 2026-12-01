import Testing
@testable import KeptCore

/// Port of `NightLockPolicyTest.kt`. Night lockdown in `LockPolicy` (issue #164, story #168): a
/// second window, ORed with the daily habit lock. Kept beside `RulesTests`, whose own cases run
/// unchanged with night lockdown off.
struct NightLockPolicyTests {
    private let now = Instant.parse("2026-11-21T12:00:00Z")
    private let chrome = "com.android.chrome"

    /// Every habit done, so only night lockdown can hold the phone.
    private func night(_ from: Int, _ until: Int, enabled: Bool = true) -> LockPolicy.Snapshot {
        LockPolicy.Snapshot(
            lockFromMinute: 7 * 60,
            dueMinute: 21 * 60,
            habitsIncomplete: false,
            breakActiveUntil: nil,
            hardAllowlist: Allowlist.build(["com.google.android.dialer"]),
            userExceptions: ["com.spotify.music"],
            launchable: [chrome, "com.spotify.music", "com.google.android.dialer"],
            nightEnabled: enabled,
            nightFromMinute: from,
            nightUntilMinute: until
        )
    }

    private func locked(_ h: Int, _ m: Int, _ s: LockPolicy.Snapshot) -> Bool {
        LockPolicy.isLockActive(now: now, localTime: LocalTime.of(h, m), s: s)
    }

    @Test func nightLockdownIsOffUnlessASnapshotSaysOtherwise() {
        let s = LockPolicy.Snapshot(
            lockFromMinute: 7 * 60, dueMinute: 21 * 60, habitsIncomplete: false, breakActiveUntil: nil,
            hardAllowlist: [], userExceptions: [], launchable: nil
        )
        #expect(!s.nightEnabled)
        #expect(!LockPolicy.isLockActive(now: now, localTime: LocalTime.of(23, 30), s: s))
        #expect(LockPolicy.lockReason(now: now, localTime: LocalTime.of(23, 30), s: s) == nil)
    }

    @Test func from22To7LocksFrom2200ThroughMidnightAndTheRolloverUntil700() {
        let s = night(22 * 60, 7 * 60)
        #expect(!locked(21, 59, s))
        #expect(locked(22, 0, s))
        #expect(locked(23, 59, s))
        #expect(locked(0, 0, s))
        #expect(locked(0, 5, s))
        #expect(locked(6, 59, s))
        #expect(!locked(7, 0, s))
    }

    @Test func midnightTo7IsUnlockedAt2359AndLockedFrom000To659() {
        let s = night(0, 7 * 60)
        #expect(!locked(23, 59, s))
        #expect(locked(0, 0, s))
        #expect(locked(6, 59, s))
        #expect(!locked(7, 0, s))
    }

    @Test func essentialsAndUserExceptionsStayOpenAtNight() {
        let s = night(23 * 60, 7 * 60)
        #expect(!LockPolicy.shouldLock(pkg: "com.google.android.dialer", now: now, localTime: LocalTime.of(23, 30), s: s))
        #expect(!LockPolicy.shouldLock(pkg: "com.android.settings", now: now, localTime: LocalTime.of(23, 30), s: s))
        #expect(!LockPolicy.shouldLock(pkg: Allowlist.ownPackage, now: now, localTime: LocalTime.of(23, 30), s: s))
        #expect(!LockPolicy.shouldLock(pkg: "com.spotify.music", now: now, localTime: LocalTime.of(23, 30), s: s))
    }

    @Test func beforeOnboardingIsDoneTheNightWindowLocksNothing() {
        #expect(!locked(23, 30, copy(night(23 * 60, 7 * 60)) { $0.onboardingDone = false }))
    }

    @Test func nightEndingDoesNotLiftAnUnfinishedDailyLock() {
        // A daily window that wraps midnight (20:00 to 08:00) around a 23:00 to 07:00 night window.
        let s = copy(night(23 * 60, 7 * 60)) {
            $0.lockFromMinute = 20 * 60
            $0.dueMinute = 8 * 60
            $0.habitsIncomplete = true
        }
        #expect(LockPolicy.lockReason(now: now, localTime: LocalTime.of(6, 59), s: s) == .night)
        #expect(LockPolicy.lockReason(now: now, localTime: LocalTime.of(7, 0), s: s) == .daily)
        #expect(locked(7, 0, s))
    }

    @Test func nightWinsWhenBothLocksHold() {
        let s = copy(night(23 * 60, 7 * 60)) {
            $0.lockFromMinute = 20 * 60
            $0.dueMinute = 8 * 60
            $0.habitsIncomplete = true
        }
        #expect(LockPolicy.isDailyLockActive(now: now, localTime: LocalTime.of(23, 30), s: s))
        #expect(LockPolicy.lockReason(now: now, localTime: LocalTime.of(23, 30), s: s) == .night)
    }

    @Test func theDailyLockAloneIsWhatProtectionGapsAreJudgedBy() {
        let nightOnly = night(23 * 60, 7 * 60)
        #expect(!LockPolicy.isDailyLockActive(now: now, localTime: LocalTime.of(23, 30), s: nightOnly))
        #expect(LockPolicy.isNightLockActive(now: now, localTime: LocalTime.of(23, 30), s: nightOnly))
        let daily = copy(nightOnly) { $0.habitsIncomplete = true }
        #expect(LockPolicy.isDailyLockActive(now: now, localTime: LocalTime.of(12, 0), s: daily))
        #expect(!LockPolicy.isNightLockActive(now: now, localTime: LocalTime.of(12, 0), s: daily))
        #expect(
            !LockPolicy.isDailyLockActive(
                now: now, localTime: LocalTime.of(12, 0), s: copy(daily) { $0.breakActiveUntil = now.plusSeconds(60) }
            )
        )
    }
}
