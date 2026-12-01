import Foundation
import KeptCore
import KeptData
import KeptLockCore
import Testing

private typealias N = LockActivityNames

private func settings(
    lockFrom: Int = 7 * 60, due: Int = 21 * 60, night: NightSetting = NightSetting(), onboardingDone: Bool = true
) -> Settings {
    Settings(
        onboardingDone: onboardingDone, lockFromMinute: lockFrom, dueMinute: due,
        nightLockEnabled: night.enabled, nightFromMinute: night.fromMinute, nightUntilMinute: night.untilMinute
    )
}

private func schedules(_ s: Settings, breakUntil: Instant? = nil, now: Instant = at(9, 0), zone: TimeZone = .gmt) -> [LockSchedule] {
    LockSchedules.of(settings: s, breakActiveUntil: breakUntil, now: now, zone: zone)
}

private func window(_ from: Int, _ until: Int) -> [LockSchedule] {
    LockSchedules.window(name: N.daily, second: N.dailySecond, fromMinute: from, untilMinute: until)
}

private let rollover = daily(N.rollover, time(0, 0), time(0, 15))

/// The Screen Time schedules that must exist for the stored settings.
struct LockSchedulesTests {
    @Test func theDefaultSettingsAreTheDailyWindowAndTheRollover() {
        #expect(schedules(settings()) == [daily(N.daily, time(7, 0), time(21, 0)), rollover])
    }

    @Test func nothingIsScheduledBeforeOnboardingIsDone() {
        #expect(schedules(settings(night: nightOn(), onboardingDone: false), breakUntil: at(9, 30)).isEmpty)
    }

    @Test func nightLockdownAddsItsWindowOnlyWhileSwitchedOn() {
        let off = NightSetting(enabled: false, fromMinute: 23 * 60, untilMinute: 7 * 60)
        #expect(schedules(settings(night: off)).map(\.name) == [N.daily, N.rollover])
        #expect(schedules(settings(night: nightOn())) == [
            daily(N.daily, time(7, 0), time(21, 0)),
            daily(N.night, time(23, 0), time(23, 59)),
            daily(N.nightSecond, time(0, 0), time(7, 0)),
            rollover,
        ])
    }

    @Test func aNightThatDoesNotWrapIsOneSchedule() {
        #expect(schedules(settings(night: nightOn(from: 0, until: 7 * 60))).filter { $0.name.hasPrefix(N.night) } == [
            daily(N.night, time(0, 0), time(7, 0)),
        ])
    }

    @Test func aDailyWindowThatWrapsPastMidnightIsSplitInTwo() {
        #expect(window(22 * 60, 6 * 60) == [
            daily(N.daily, time(22, 0), time(23, 59)),
            daily(N.dailySecond, time(0, 0), time(6, 0)),
        ])
    }

    @Test func aWindowThatClosesAtMidnightNeedsNoMorningPart() {
        // 7:00 am to midnight: the rollover schedule is the wake-up at 00:00.
        #expect(window(7 * 60, 0) == [daily(N.daily, time(7, 0), time(23, 59))])
        #expect(schedules(settings(lockFrom: 7 * 60, due: 0)).contains(rollover))
    }

    @Test func aWindowThatOpensAtMidnightStartsThere() {
        #expect(window(0, 6 * 60) == [daily(N.daily, time(0, 0), time(6, 0))])
    }

    @Test func anEveningPartShorterThan15MinutesEndsAtTheLockStartInstead() {
        // 11:50 pm to 6:00 am: 11:50 to 11:59 is 9 minutes, too short to register.
        #expect(window(23 * 60 + 50, 6 * 60) == [
            daily(N.daily, time(23, 35), time(23, 50)),
            daily(N.dailySecond, time(0, 0), time(6, 0)),
        ])
        // 11:44 pm is the last start with room for its own 15 minutes.
        #expect(window(23 * 60 + 44, 6 * 60).first == daily(N.daily, time(23, 44), time(23, 59)))
        #expect(window(23 * 60 + 45, 6 * 60).first == daily(N.daily, time(23, 30), time(23, 45)))
    }

    @Test func aMorningPartShorterThan15MinutesStartsAtTheGiveUpTimeInstead() {
        // 10:00 pm to 12:10 am: midnight to 12:10 is too short.
        #expect(window(22 * 60, 10) == [
            daily(N.daily, time(22, 0), time(23, 59)),
            daily(N.dailySecond, time(0, 10), time(0, 25)),
        ])
        #expect(window(22 * 60, 15).last == daily(N.dailySecond, time(0, 0), time(0, 15)))
    }

    @Test func aWindowShorterThan15MinutesGetsAWakeUpAtEachEnd() {
        // What a tester sets with `-lockFrom` and `-due` to see the lock start in two minutes.
        #expect(window(10 * 60, 10 * 60 + 8) == [
            daily(N.daily, time(10, 0), time(10, 15)),
            daily(N.dailySecond, time(10, 8), time(10, 23)),
        ])
        #expect(window(10 * 60, 10 * 60 + 15) == [daily(N.daily, time(10, 0), time(10, 15))])
        // Too close to midnight to start there: each ends at its time instead.
        #expect(window(23 * 60 + 40, 23 * 60 + 50) == [
            daily(N.daily, time(23, 40), time(23, 55)),
            daily(N.dailySecond, time(23, 35), time(23, 50)),
        ])
    }

    @Test func aWindowWithNoLengthIsNeverOpenAndHasNoSchedule() {
        #expect(window(9 * 60, 9 * 60).isEmpty)
        #expect(schedules(settings(lockFrom: 9 * 60, due: 9 * 60)) == [rollover])
    }

    /// Every window there is, minute by minute: whatever the two times, each schedule can be
    /// registered (inside one day, 15 minutes or more) and the monitor is woken when the window
    /// opens and when it closes.
    @Test func everyWindowIsRegistrableAndWakesTheMonitorAtBothEnds() {
        var failures: [String] = []
        for from in 0..<1440 {
            for until in 0..<1440 where until != from {
                let parts = window(from, until)
                let wakeUps = Set(parts.flatMap { [$0.start.secondOfDay / 60, $0.end.secondOfDay / 60] })
                let registrable = parts.allSatisfy { part in
                    part.repeats && part.start.second == 0 && part.end.second == 0 && part.end.secondOfDay <= (23 * 60 + 59) * 60
                        && part.lengthSeconds >= LockSchedules.minMinutes * 60
                }
                // Midnight as the closing time is the rollover schedule's wake-up.
                let closes = wakeUps.contains(until) || until == 0
                let named = parts.map(\.name) == Array([N.daily, N.dailySecond].prefix(parts.count))
                if parts.isEmpty || parts.count > 2 || !registrable || !wakeUps.contains(from) || !closes || !named {
                    failures.append("\(from) to \(until): \(parts)")
                    if failures.count > 5 { break }
                }
            }
            if failures.count > 5 { break }
        }
        #expect(failures.isEmpty, "\(failures)")
    }

    @Test func atMostSixSchedulesAreEverRegistered() {
        let all = schedules(settings(lockFrom: 22 * 60, due: 6 * 60, night: nightOn()), breakUntil: at(9, 30))
        #expect(all.map(\.name) == [N.daily, N.dailySecond, N.night, N.nightSecond, N.breakEnd, N.rollover])
        #expect(Set(all.map(\.name)).count == all.count)
        #expect(all.count <= LockSchedules.maxActivities)
        #expect(all.allSatisfy { $0.name.hasPrefix(N.prefix) })
    }

    // MARK: The break

    @Test func aRunningBreakSchedulesItsLast15Minutes() {
        // A 30 minute break taken at 9:00:20.
        let until = at(9, 30).plusSeconds(20)
        let schedule = LockSchedule(name: N.breakEnd, start: time(9, 15, 20), end: time(9, 30, 20), repeats: false)
        #expect(LockSchedules.breakEnd(until: until, zone: .gmt) == schedule)
        #expect(schedules(settings(), breakUntil: until, now: at(9, 0).plusSeconds(20)).contains(schedule))
        #expect(schedule.lengthSeconds == 15 * 60)
    }

    @Test func theBreaksEndIsRoundedUpToTheSecondSoTheWakeUpIsNotEarly() {
        // A schedule is set to the second; a break ends at whatever millisecond it was taken.
        let until = at(9, 30).plusSeconds(20).plusMillis(1)
        #expect(LockSchedules.breakEnd(until: until, zone: .gmt).end == time(9, 30, 21))
        #expect(LockSchedules.breakEnd(until: at(9, 30).plusSeconds(20), zone: .gmt).end == time(9, 30, 20))
        // Rounded up over midnight, it is a break that ends as the day starts.
        let lastMoment = at(23, 59).plusSeconds(59).plusMillis(500)
        #expect(LockSchedules.breakEnd(until: lastMoment, zone: .gmt) == LockSchedule(name: N.breakEnd, start: time(0, 0), end: time(0, 15), repeats: false))
    }

    @Test func theBreakScheduleStaysTheSameAsTheBreakRunsDown() {
        // It is compared with the one registered on every refresh; one that moved with the clock
        // would be registered again each time.
        let until = at(10, 0)
        let early = schedules(settings(), breakUntil: until, now: at(9, 0))
        let late = schedules(settings(), breakUntil: until, now: at(9, 59))
        #expect(early == late)
    }

    @Test func a15MinuteBreakIsScheduledFromItsOwnStart() {
        let start = at(14, 2).plusSeconds(7)
        let schedule = LockSchedules.breakEnd(until: start.plusSeconds(15 * 60), zone: .gmt)
        #expect(schedule.start == time(14, 2, 7))
        #expect(schedule.end == time(14, 17, 7))
    }

    @Test func aBreakThatEndsJustAfterMidnightIsScheduledFromItsEnd() {
        // 11:50 pm plus 15 minutes: the last 15 minutes would run past midnight.
        let until = at(0, 5, on: wednesday.plusDays(1))
        let schedule = LockSchedules.breakEnd(until: until, zone: .gmt)
        #expect(schedule == LockSchedule(name: N.breakEnd, start: time(0, 5), end: time(0, 20), repeats: false))
        // From 12:15 am on there is room before it again.
        #expect(LockSchedules.breakEnd(until: at(0, 15), zone: .gmt).start == time(0, 0))
    }

    @Test func aBreakThatIsOverSchedulesNothing() {
        let until = at(9, 30)
        #expect(!schedules(settings(), breakUntil: until, now: until).contains { $0.name == N.breakEnd })
        #expect(!schedules(settings(), breakUntil: nil).contains { $0.name == N.breakEnd })
        #expect(schedules(settings(), breakUntil: until, now: until.minusSeconds(1)).contains { $0.name == N.breakEnd })
    }

    @Test func theBreakIsScheduledOnTheLocalClock() {
        let tokyo = TimeZone(identifier: "Asia/Tokyo")!
        // 01:30 GMT is 10:30 am in Tokyo.
        let schedule = LockSchedules.breakEnd(until: at(1, 30), zone: tokyo)
        #expect(schedule.start == time(10, 15))
        #expect(schedule.end == time(10, 30))
    }
}

/// What to change so Screen Time monitors exactly the schedules wanted.
struct ScheduleSyncTests {
    private let wanted = [daily(N.daily, time(7, 0), time(21, 0)), rollover]

    @Test func withNothingMonitoredEverythingIsRegistered() {
        #expect(ScheduleSync.changes(wanted: wanted, monitored: []) == ScheduleSync.Changes(stop: [], start: wanted))
    }

    @Test func whatIsAlreadyMonitoredAsWantedIsLeftAlone() {
        // This is what ends the loop of a registration waking the monitor, which refreshes.
        let changes = ScheduleSync.changes(wanted: wanted, monitored: wanted.reversed())
        #expect(changes.isEmpty)
    }

    @Test func aScheduleWhoseTimesChangedIsStoppedAndRegisteredAgain() {
        let moved = daily(N.daily, time(8, 0), time(21, 0))
        #expect(ScheduleSync.changes(wanted: [moved, rollover], monitored: wanted) == ScheduleSync.Changes(stop: [N.daily], start: [moved]))
    }

    @Test func aScheduleNoLongerWantedIsStopped() {
        let night = [daily(N.night, time(23, 0), time(23, 59)), daily(N.nightSecond, time(0, 0), time(7, 0))]
        #expect(ScheduleSync.changes(wanted: wanted, monitored: wanted + night) == ScheduleSync.Changes(stop: [N.night, N.nightSecond], start: []))
    }

    @Test func aFinishedBreaksScheduleIsStopped() {
        let breakEnd = LockSchedule(name: N.breakEnd, start: time(9, 15), end: time(9, 30), repeats: false)
        #expect(ScheduleSync.changes(wanted: wanted, monitored: wanted + [breakEnd]).stop == [N.breakEnd])
    }

    @Test func aNewBreakReplacesTheLastOnesSchedule() {
        let old = LockSchedule(name: N.breakEnd, start: time(9, 15), end: time(9, 30), repeats: false)
        let new = LockSchedule(name: N.breakEnd, start: time(15, 0), end: time(15, 15), repeats: false)
        #expect(ScheduleSync.changes(wanted: wanted + [new], monitored: wanted + [old]) == ScheduleSync.Changes(stop: [N.breakEnd], start: [new]))
    }

    @Test func beforeOnboardingEverythingMonitoredIsStopped() {
        #expect(ScheduleSync.changes(wanted: [], monitored: wanted) == ScheduleSync.Changes(stop: [N.daily, N.rollover], start: []))
    }
}
