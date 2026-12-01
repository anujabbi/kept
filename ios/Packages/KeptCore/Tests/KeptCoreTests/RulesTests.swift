import Testing
@testable import KeptCore

// Port of `RulesTest.kt`, which holds five test classes.

/// Port of `LevelTest`.
struct LevelTests {
    @Test func levelUpAndDownWithFloorOfOne() {
        #expect(LevelRules.up(4) == 5)
        #expect(LevelRules.down(4) == 3)
        #expect(LevelRules.down(1) == 1)
        #expect(LevelRules.down(0) == 1)
    }
}

/// Port of `BreakCapTest`.
struct BreakCapTests {
    private let now = Instant.parse("2026-09-05T12:00:00Z")

    @Test func threeBreaksInSevenDaysExhaustsTheCap() {
        let breaks = [now.minusMillis(Millis.ofDays(1)), now.minusMillis(Millis.ofDays(3)), now.minusMillis(Millis.ofHours(2))]
        #expect(BreakCap.remaining(breakTimes: breaks, now: now) == 0)
        #expect(BreakCap.nextBreakIsOverCap(breakTimes: breaks, now: now))
    }

    @Test func breaksOlderThanSevenDaysRollOutOfTheWindow() {
        let breaks = [
            now.minusMillis(Millis.ofDays(8)),
            now.minusMillis(Millis.ofDays(7)).minusSeconds(1),
            now.minusMillis(Millis.ofDays(2)),
        ]
        #expect(BreakCap.remaining(breakTimes: breaks, now: now) == 2)
        #expect(!BreakCap.nextBreakIsOverCap(breakTimes: breaks, now: now))
    }

    @Test func noBreaksMeansThreeRemaining() {
        #expect(BreakCap.remaining(breakTimes: [], now: now) == 3)
    }
}

/// Port of `StreakRulesTest`.
struct StreakRulesTests {
    @Test func shieldIsNotWastedOnAZeroStreak() {
        let r = StreakRules.apply(
            streak: 0, shieldAvailable: true, outcome: StreakRules.DayOutcome(allHabitsDone: false, unprotected: false, writtenOff: false)
        )
        #expect(r.streak == 0)
        #expect(r.shieldAvailable)
        #expect(!r.shieldConsumed)
    }

    @Test func shieldRefillsWhenISOWeekChanges() {
        let sunday = LocalDate.of(2026, 9, 6)
        let monday = LocalDate.of(2026, 9, 7)
        let used = SprigState(shieldAvailable: false, shieldWeekKey: StreakRules.weekKey(sunday))
        #expect(!StreakRules.refillShield(state: used, today: sunday).shieldAvailable)
        #expect(StreakRules.refillShield(state: used, today: monday).shieldAvailable)
    }
}

/// Port of `LockPolicyTest`.
struct LockPolicyTests {
    private let now = Instant.parse("2026-09-05T12:00:00Z")
    private let base = LockPolicy.Snapshot(
        lockFromMinute: 7 * 60,
        dueMinute: 21 * 60,
        habitsIncomplete: true,
        breakActiveUntil: nil,
        hardAllowlist: Allowlist.build(["com.google.android.dialer", "com.android.launcher3"]),
        userExceptions: ["com.spotify.music"],
        launchable: ["com.instagram.android", "com.spotify.music", "com.google.android.dialer", "com.android.chrome"]
    )

    @Test func dialerCanNeverBeLocked() {
        #expect(!LockPolicy.shouldLock(pkg: "com.google.android.dialer", now: now, localTime: LocalTime.of(12, 0), s: base))
        #expect(!LockPolicy.shouldLock(pkg: "com.android.dialer", now: now, localTime: LocalTime.of(12, 0), s: base))
        #expect(!LockPolicy.shouldLock(pkg: "com.android.emergency", now: now, localTime: LocalTime.of(12, 0), s: base))
        #expect(!LockPolicy.shouldLock(pkg: "com.android.settings", now: now, localTime: LocalTime.of(12, 0), s: base))
        #expect(!LockPolicy.shouldLock(pkg: Allowlist.ownPackage, now: now, localTime: LocalTime.of(12, 0), s: base))
    }

    @Test func everythingLaunchableIsLockedByDefaultInsideTheWindow() {
        #expect(LockPolicy.shouldLock(pkg: "com.instagram.android", now: now, localTime: LocalTime.of(12, 0), s: base))
        #expect(LockPolicy.shouldLock(pkg: "com.android.chrome", now: now, localTime: LocalTime.of(7, 0), s: base))
    }

    @Test func userExceptionsAreNotLocked() {
        #expect(!LockPolicy.shouldLock(pkg: "com.spotify.music", now: now, localTime: LocalTime.of(12, 0), s: base))
    }

    @Test func aProtectedPackageIsOneTheLockCoversWheneverTheWindowIsOpen() {
        // Used to decide, after the fact, whether a package resumed during a gap was one the lock
        // would have stopped (issue #2). Time plays no part: the window is judged separately.
        #expect(LockPolicy.isProtectedPackage(pkg: "com.instagram.android", s: base))
        #expect(!LockPolicy.isProtectedPackage(pkg: "com.spotify.music", s: base))
        #expect(!LockPolicy.isProtectedPackage(pkg: "com.google.android.dialer", s: base))
        #expect(!LockPolicy.isProtectedPackage(pkg: "com.android.providers.media", s: base))
        // Launchability unknown: assume anything could have been locked.
        #expect(LockPolicy.isProtectedPackage(pkg: "com.android.providers.media", s: copy(base) { $0.launchable = nil }))
    }

    @Test func outsideTheWindowNothingIsLocked() {
        #expect(!LockPolicy.shouldLock(pkg: "com.instagram.android", now: now, localTime: LocalTime.of(6, 59), s: base))
        #expect(!LockPolicy.shouldLock(pkg: "com.instagram.android", now: now, localTime: LocalTime.of(21, 0), s: base))
    }

    @Test func windowThatWrapsMidnight() {
        let s = copy(base) {
            $0.lockFromMinute = 22 * 60
            $0.dueMinute = 6 * 60
        }
        #expect(LockPolicy.isWindowActive(localTime: LocalTime.of(23, 0), s: s))
        #expect(LockPolicy.isWindowActive(localTime: LocalTime.of(2, 0), s: s))
        #expect(!LockPolicy.isWindowActive(localTime: LocalTime.of(12, 0), s: s))
    }

    @Test func habitsCompleteReleasesTheLock() {
        #expect(
            !LockPolicy.shouldLock(
                pkg: "com.instagram.android", now: now, localTime: LocalTime.of(12, 0), s: copy(base) { $0.habitsIncomplete = false }
            )
        )
    }

    @Test func activeBreakSuspendsTheLockUntilItExpires() {
        let s = copy(base) { $0.breakActiveUntil = now.plusSeconds(600) }
        #expect(!LockPolicy.shouldLock(pkg: "com.instagram.android", now: now, localTime: LocalTime.of(12, 0), s: s))
        #expect(LockPolicy.shouldLock(pkg: "com.instagram.android", now: now.plusSeconds(601), localTime: LocalTime.of(12, 10), s: s))
    }

    /// Issue #4: the lock screen on top of a package must come down when that package is excepted.
    @Test func theLockScreenComesDownAsSoonAsItsPackageIsExcepted() {
        #expect(LockPolicy.lockScreenShouldStay(pkg: "com.instagram.android", now: now, localTime: LocalTime.of(12, 0), s: base))
        let excepted = copy(base) { $0.userExceptions = base.userExceptions.union(["com.instagram.android"]) }
        #expect(!LockPolicy.lockScreenShouldStay(pkg: "com.instagram.android", now: now, localTime: LocalTime.of(12, 0), s: excepted))
    }

    @Test func theLockScreenStillComesDownWhenTheLockItselfLifts() {
        #expect(
            !LockPolicy.lockScreenShouldStay(
                pkg: "com.instagram.android", now: now, localTime: LocalTime.of(12, 0), s: copy(base) { $0.habitsIncomplete = false }
            )
        )
        #expect(!LockPolicy.lockScreenShouldStay(pkg: "com.instagram.android", now: now, localTime: LocalTime.of(21, 0), s: base))
        #expect(
            !LockPolicy.lockScreenShouldStay(
                pkg: "com.instagram.android", now: now, localTime: LocalTime.of(12, 0),
                s: copy(base) { $0.breakActiveUntil = now.plusSeconds(600) }
            )
        )
    }

    /// A package the installed-apps source has not caught up with yet (issue #4: the launchable set
    /// was cached for five minutes and never invalidated) is still covered by the lock screen that
    /// is already showing for it; only the exception list may take it away.
    @Test func theLockScreenIgnoresLaunchability() {
        #expect(LockPolicy.lockScreenShouldStay(pkg: "com.newly.installed", now: now, localTime: LocalTime.of(12, 0), s: base))
        #expect(!LockPolicy.shouldLock(pkg: "com.newly.installed", now: now, localTime: LocalTime.of(12, 0), s: base))
    }

    @Test func withoutAPackageTheLockScreenFollowsTheGlobalLock() {
        #expect(LockPolicy.lockScreenShouldStay(pkg: nil, now: now, localTime: LocalTime.of(12, 0), s: base))
        #expect(
            !LockPolicy.lockScreenShouldStay(pkg: "", now: now, localTime: LocalTime.of(12, 0), s: copy(base) { $0.habitsIncomplete = false })
        )
    }

    @Test func allowlistFiltersThePicker() {
        let apps = ["com.instagram.android", "com.google.android.dialer", Allowlist.ownPackage]
        let pickable = Allowlist.pickable(items: apps, packageOf: { $0 }, hard: base.hardAllowlist)
        #expect(pickable == ["com.instagram.android"])
    }
}

/// Port of `EvolutionTest`.
struct EvolutionTests {
    @Test func formThresholds() {
        #expect(SprigForm.forStreak(0) == .sprig)
        #expect(SprigForm.forStreak(2) == .sprig)
        #expect(SprigForm.forStreak(3) == .bud)
        #expect(SprigForm.forStreak(7) == .bloom)
        #expect(SprigForm.forStreak(20) == .thicket)
        #expect(SprigForm.forStreak(30) == .grove)
        #expect(SprigForm.forStreak(99) == .ancient)
        #expect(SprigForm.forStreak(500) == .celestial)
    }

    @Test func nextFormAfterCurrent() {
        #expect(SprigForm.next(.sprig) == .bud)
        #expect(SprigForm.next(.celestial) == nil)
    }
}
