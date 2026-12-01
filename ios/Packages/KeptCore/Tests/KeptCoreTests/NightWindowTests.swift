import Testing
@testable import KeptCore

/// Port of `NightWindowTest.kt`. The Night lockdown setting's rules (issue #164, story #168).
struct NightWindowTests {
    private let off = NightSetting(enabled: false, fromMinute: 23 * 60, untilMinute: 7 * 60)
    private var on: NightSetting { copy(off) { $0.enabled = true } }

    private func plain(_ s: String) -> String { s.plain(SettingsCopy.nbsp) }

    @Test func aWindowIsAsLongAsTheMinutesFromStartToEndPastMidnight() {
        #expect(NightWindow.lengthMinutes(from: 23 * 60, until: 7 * 60) == 8 * 60)
        #expect(NightWindow.lengthMinutes(from: 0, until: 7 * 60) == 7 * 60)
        #expect(NightWindow.lengthMinutes(from: 60, until: 5 * 60) == 4 * 60)
        #expect(NightWindow.lengthMinutes(from: 23 * 60, until: 23 * 60) == 0)
    }

    @Test func aWindowMustBe1To12HoursLong() {
        #expect(NightWindow.isValid(from: 23 * 60, until: 7 * 60))
        #expect(NightWindow.isValid(from: 23 * 60, until: 0), "exactly 1 hour")
        #expect(NightWindow.isValid(from: 22 * 60, until: 10 * 60), "exactly 12 hours")
        #expect(!NightWindow.isValid(from: 23 * 60, until: 23 * 60), "the end equals the start")
        #expect(!NightWindow.isValid(from: 23 * 60, until: 23 * 60 + 59), "59 minutes")
        #expect(!NightWindow.isValid(from: 23 * 60, until: 23 * 60 + 30), "30 minutes")
        #expect(!NightWindow.isValid(from: 22 * 60, until: 10 * 60 + 1), "12 hours and a minute")
        #expect(!NightWindow.isValid(from: 23 * 60, until: 22 * 60), "23 hours")
    }

    @Test func turningTheSwitchOnWithNothingElseChangedStores11PmTo7Am() throws {
        let edit = try #require(NightEdit.switch(current: NightSetting(), on: true))
        #expect(edit.result == NightSetting(enabled: true, fromMinute: 1380, untilMinute: 420))
        #expect(edit.confirm == nil, "turning it on never opens a lock")
    }

    @Test func turningTheSwitchOffAsksInItsOwnWordsAndKeepsTheTimes() throws {
        let edit = try #require(NightEdit.switch(current: copy(on) { $0.fromMinute = 22 * 60 }, on: false))
        #expect(edit.result == NightSetting(enabled: false, fromMinute: 22 * 60, untilMinute: 7 * 60))
        #expect(edit.confirm == "Your apps are locked right now. Turning off night lockdown opens them. Still turn it off?")
    }

    @Test func aSwitchThatChangesNothingDoesNothing() {
        #expect(NightEdit.switch(current: on, on: true) == nil)
        #expect(NightEdit.switch(current: off, on: false) == nil)
    }

    @Test func pickingAPresetStartStoresIt() throws {
        #expect(try #require(NightEdit.start(current: on, picked: 1320)).result.fromMinute == 1320)
        #expect(try #require(NightEdit.start(current: on, picked: 0)).result.fromMinute == 0)
        #expect(try #require(NightEdit.start(current: copy(on) { $0.fromMinute = 0 }, picked: 1380)).result.fromMinute == 1380)
        #expect(NightEdit.start(current: on, picked: 1380) == nil, "11 pm is already saved")
    }

    @Test func aCustomStartAndACustomEndSave() throws {
        #expect(
            try #require(NightEdit.start(current: on, picked: 21 * 60 + 30)).result
                == NightSetting(enabled: true, fromMinute: 21 * 60 + 30, untilMinute: 7 * 60)
        )
        #expect(
            try #require(NightEdit.end(current: on, picked: 6 * 60 + 30)).result
                == NightSetting(enabled: true, fromMinute: 23 * 60, untilMinute: 6 * 60 + 30)
        )
    }

    @Test func aStartOrAnEndThatBreaksThe1To12HourRuleIsNotAnEdit() {
        #expect(NightEdit.end(current: on, picked: 23 * 60) == nil, "end equals start")
        #expect(NightEdit.end(current: on, picked: 23 * 60 + 30) == nil, "30 minutes long")
        #expect(NightEdit.end(current: on, picked: 12 * 60) == nil, "13 hours long")
        #expect(NightEdit.start(current: on, picked: 18 * 60) == nil, "start 13 hours before the end")
        #expect(NightEdit.start(current: on, picked: 7 * 60) == nil, "start equals the end")
    }

    @Test func startingLaterOrEndingEarlierAsksStartingEarlierOrEndingLaterDoesNot() throws {
        #expect(try #require(NightEdit.start(current: on, picked: 0)).confirm == SettingsCopy.nightStartWhileLocked)
        #expect(try #require(NightEdit.end(current: on, picked: 6 * 60)).confirm == SettingsCopy.nightEndWhileLocked)
        #expect(try #require(NightEdit.start(current: on, picked: 22 * 60)).confirm == nil)
        #expect(try #require(NightEdit.end(current: on, picked: 8 * 60)).confirm == nil)
    }

    @Test func aNewWindowCoversTheOldOneOnlyWhenEveryLockedMinuteStaysLocked() {
        // 23:00 to 07:00 inside 22:00 to 08:00.
        #expect(NightWindow.covers(newFrom: 22 * 60, newUntil: 8 * 60, oldFrom: 23 * 60, oldUntil: 7 * 60))
        #expect(NightWindow.covers(newFrom: 23 * 60, newUntil: 7 * 60, oldFrom: 23 * 60, oldUntil: 7 * 60))
        #expect(!NightWindow.covers(newFrom: 0, newUntil: 7 * 60, oldFrom: 23 * 60, oldUntil: 7 * 60))
        #expect(!NightWindow.covers(newFrom: 23 * 60, newUntil: 6 * 60, oldFrom: 23 * 60, oldUntil: 7 * 60))
        // The same length, moved: some locked minutes open.
        #expect(!NightWindow.covers(newFrom: 1 * 60, newUntil: 9 * 60, oldFrom: 23 * 60, oldUntil: 7 * 60))
    }

    @Test func everyConfirmStartsTheWayTheOtherLockConfirmsDo() {
        for c in [SettingsCopy.nightOffWhileLocked, SettingsCopy.nightStartWhileLocked, SettingsCopy.nightEndWhileLocked] {
            #expect(c.hasPrefix("Your apps are locked right now. "), "\(c)")
        }
    }
}
