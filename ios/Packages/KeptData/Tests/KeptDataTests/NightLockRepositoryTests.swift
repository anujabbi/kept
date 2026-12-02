import KeptCore
import Testing
@testable import KeptData

/// Port of `NightLockRepositoryTest`. Night lockdown against the real stores (issue #164, story
/// #168): the setting's defaults and keys, a break taken at night, and where a protection gap is
/// recorded. Real repositories and preferences on an in-memory store, with a clock the test winds.
struct NightLockRepositoryTests {
    private let store: TestStore
    private var g: KeptGraph { store.graph }

    /// 23:30 on Saturday 21 November: inside the default 11:00 pm to 7:00 am night window, and
    /// after the default daily window closed at 9:00 pm.
    init() throws {
        store = try TestStore("2026-11-21", "23:30")
    }

    private func reason() async throws -> LockReason? {
        LockPolicy.lockReason(now: g.time.now(), localTime: g.time.localTime(), s: try await g.lock.currentState().snapshot(hardAllowlist: [], launchable: nil))
    }

    /// The three night values as stored, as the Kotlin test's `Triple`.
    private struct Night: Equatable {
        var enabled: Bool
        var from: Int
        var until: Int
    }

    private func night() async throws -> Night {
        let s = try await g.prefs.currentSettings()
        return Night(enabled: s.nightLockEnabled, from: s.nightFromMinute, until: s.nightUntilMinute)
    }

    @Test func aFreshInstallAndAnUpgradeWithNoNightKeysBothReadNightLockdownOff() async throws {
        // Nothing stored at all: a fresh install.
        #expect(try await g.prefs.currentSettings() == Settings())
        #expect(try await !g.prefs.currentSettings().nightLockEnabled)
        // An install from before night lockdown has its other keys and none of the night ones:
        // a missing key reads as its default, which is off.
        #expect(!Settings(onboardingDone: true, lockFromMinute: 8 * 60, dueMinute: 20 * 60).nightLockEnabled)
        // Android stores the watcher's heartbeat here, which the iPhone does not keep; a must-do
        // mark is likewise a stored key that is none of the night ones.
        try await g.prefs.markMustDoNotified(goalId: 1, date: "2026-11-21")
        let upgraded = try await g.prefs.currentSettings()
        #expect(!upgraded.nightLockEnabled)
        #expect(upgraded.nightFromMinute == 23 * 60)
        #expect(upgraded.nightUntilMinute == 7 * 60)
        #expect(try await reason() == nil, "off, nothing locks at night")
    }

    @Test func theThreeNightValuesAreStoredAndReadBack() async throws {
        try await g.prefs.updateSettings { stored in
            var s = stored
            s.nightLockEnabled = true
            return s
        }
        #expect(try await night() == Night(enabled: true, from: 1380, until: 420))
        try await g.prefs.updateSettings { stored in
            var s = stored
            s.nightFromMinute = 0
            s.nightUntilMinute = 6 * 60 + 30
            return s
        }
        #expect(try await night() == Night(enabled: true, from: 0, until: 390))
        try await g.prefs.updateSettings { stored in
            var s = stored
            s.nightLockEnabled = false
            return s
        }
        #expect(try await night() == Night(enabled: false, from: 0, until: 390))
    }

    @Test func theLockStateCarriesTheNightSettingAndNightHoldsWithEveryHabitDone() async throws {
        try await g.prefs.updateSettings { stored in
            var s = stored
            s.onboardingDone = true
            s.nightLockEnabled = true
            return s
        }
        let id = try await g.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
        _ = try await g.habits.markDone(habitId: id)
        let state = try await g.lock.currentState()
        #expect(state.today.allDone)
        #expect(state.isLockActiveNow(now: g.time.now(), localTime: g.time.localTime()))
        #expect(state.isNightLockActiveNow(now: g.time.now(), localTime: g.time.localTime()))
        #expect(!state.isDailyLockActiveNow(now: g.time.now(), localTime: g.time.localTime()))
        #expect(try await reason() == .night)
    }

    @Test func aBreakAtNightOpensAppsForTheConfiguredTimeCostsALevelWiltsSprigAndCountsTowardTheCap() async throws {
        try await g.prefs.updateSettings { stored in
            var s = stored
            s.onboardingDone = true
            s.nightLockEnabled = true
            s.breakDurationMin = 15
            return s
        }
        try await g.prefs.updateSprig { stored in
            var s = stored
            s.level = 4
            s.wilted = false
            return s
        }
        #expect(try await reason() == .night)

        let b = try await g.lock.breakLock()
        #expect(b.unlockedUntil == g.time.nowMillis() + 15 * 60_000)
        #expect(!b.overCap)
        #expect(try await reason() == nil, "a break pauses night lockdown")
        #expect(try await g.prefs.currentSprig().level == 3)
        #expect(try await g.prefs.currentSprig().wilted)
        #expect(try await g.lock.currentState().breaksUsedThisWeek == 1)
        let day = try #require(try await g.database.dayRecordDao().get("2026-11-21"))
        #expect(day.breaksUsed == 1)
        #expect(!day.writtenOff)

        // The break runs out while still inside the window: locked again.
        store.clock.advance(byMillis: Millis.ofMinutes(16))
        #expect(try await reason() == .night)
    }

    @Test func aFourthBreakIn7DaysAtNightWritesOffTheCalendarDayItHappenedOn() async throws {
        try await g.prefs.updateSettings { stored in
            var s = stored
            s.onboardingDone = true
            s.nightLockEnabled = true
            s.breakDurationMin = 15
            return s
        }
        try await g.prefs.updateSprig { stored in
            var s = stored
            s.level = 6
            return s
        }
        // Three breaks on earlier nights of the same week.
        for daysAgo in [5, 3, 1] {
            store.clock.now = at("2026-11-21", "23:30").minusMillis(Millis.ofDays(daysAgo))
            #expect(try await !g.lock.breakLock().overCap)
        }
        // The fourth, after midnight: the calendar day it happens on is the 22nd, not the 21st the
        // night started on.
        store.clock.now = at("2026-11-22", "00:30")
        #expect(try await reason() == .night)
        #expect(try await g.lock.currentState().nextBreakOverCap)
        let fourth = try await g.lock.breakLock()
        #expect(fourth.overCap)
        #expect(fourth.date == "2026-11-22")
        #expect(try #require(try await g.database.dayRecordDao().get("2026-11-22")).writtenOff)
        #expect(try #require(try await g.database.dayRecordDao().get("2026-11-20")).writtenOff == false, "the night before is not the day written off")
        #expect(try await g.database.dayRecordDao().get("2026-11-21") == nil, "the 21st had no break and has no record from this")
        #expect(try await g.prefs.currentSprig().level == 2)
    }

    @Test func nightLockdownAloneWritesNothingToTheDay() async throws {
        try await g.prefs.updateSettings { stored in
            var s = stored
            s.onboardingDone = true
            s.nightLockEnabled = true
            return s
        }
        #expect(try await reason() == .night)
        store.clock.now = at("2026-11-22", "00:05")
        #expect(try await reason() == .night)
        #expect(try await g.database.dayRecordDao().get("2026-11-21") == nil)
        #expect(try await g.database.dayRecordDao().get("2026-11-22") == nil)
        #expect(try #require(await g.lock.observeGapsToday().first()).isEmpty)
    }

    @Test func aProtectionGapIsRecordedAgainstToday() async throws {
        store.clock.now = at("2026-11-21", "12:00")
        try await g.lock.recordProtectionGap(
            startMillis: g.time.nowMillis() - 600_000, endMillis: g.time.nowMillis(), reason: "The lock was off while you were using the phone"
        )
        #expect(try #require(try await g.database.dayRecordDao().get("2026-11-21")).unprotected)
        #expect(try #require(await g.lock.observeGapsToday().first()).map(\.date) == ["2026-11-21"])
    }
}
