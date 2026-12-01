import Testing
@testable import KeptCore

/// Port of `LevelGrantTest.kt`. The same-day level is granted once and taken back only if it was
/// granted (issue #7). The give-up time is a mutable setting, so eligibility must be a stored fact
/// rather than something recomputed at undo time.
struct LevelGrantTests {
    private let today = "2026-09-05"

    @Test func finishingOnTimeGrantsALevelAndRecordsTheDay() {
        let after = LevelRules.grantForDay(state: SprigState(level: 3), today: today, allDoneOnTime: true)
        #expect(after.level == 4)
        #expect(after.levelGrantedDate == today)
    }

    @Test func finishingAfterTheGiveUpTimeGrantsNothing() {
        let after = LevelRules.grantForDay(state: SprigState(level: 3), today: today, allDoneOnTime: false)
        #expect(after.level == 3)
        #expect(after.levelGrantedDate == nil)
    }

    @Test func theLevelIsGrantedOncePerDay() {
        var s = LevelRules.grantForDay(state: SprigState(level: 3), today: today, allDoneOnTime: true)
        s = LevelRules.grantForDay(state: s, today: today, allDoneOnTime: true)
        #expect(s.level == 4)
    }

    @Test func movingTheGiveUpTimeEarlierThenUndoingStillTakesBackTheGrantedLevel() {
        // Granted at 20:00 against a 21:00 give-up time...
        let granted = LevelRules.grantForDay(state: SprigState(level: 3), today: today, allDoneOnTime: true)
        // ...the user then moves the give-up time to 19:00, so recomputing would now say "late"
        // and refund nothing. The stored grant is what counts.
        let undone = LevelRules.revokeForDay(state: granted, today: today)
        #expect(undone.level == 3)
        #expect(undone.levelGrantedDate == nil)
    }

    @Test func movingTheGiveUpTimeLaterThenUndoingDoesNotTakeBackALevelNeverGranted() {
        // Ticked at 22:00 against a 21:00 give-up time: late, so no level.
        let notGranted = LevelRules.grantForDay(state: SprigState(level: 3), today: today, allDoneOnTime: false)
        // The user then moves the give-up time to 23:00, so recomputing would now say "on time"
        // and take a level away. The stored grant says there is nothing to take.
        let undone = LevelRules.revokeForDay(state: notGranted, today: today)
        #expect(undone.level == 3)
        #expect(undone.levelGrantedDate == nil)
    }

    @Test func anUndoOnALaterDayDoesNotTouchAnEarlierDaysGrant() {
        let granted = LevelRules.grantForDay(state: SprigState(level: 3), today: today, allDoneOnTime: true)
        let undone = LevelRules.revokeForDay(state: granted, today: "2026-09-06")
        #expect(undone.level == 4)
        #expect(undone.levelGrantedDate == today)
    }

    @Test func theLevelNeverDropsBelowTheFloor() {
        let s = SprigState(level: LevelRules.floor, levelGrantedDate: today)
        #expect(LevelRules.revokeForDay(state: s, today: today).level == LevelRules.floor)
    }
}
