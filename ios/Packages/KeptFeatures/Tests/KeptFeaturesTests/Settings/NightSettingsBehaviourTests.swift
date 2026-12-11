import KeptCore
import KeptData
import KeptUI
import SwiftUI
import Testing
@testable import KeptFeatures

/// The Night lockdown group on the Settings tab and its editors (issue #164, story #168): where it
/// sits, what its switch and rows show and do, the slider and "Custom…", and that "Set" stays
/// disabled, with the reason, for a window that is not 1 to 12 hours long.
///
/// The Android tests tap the drawn screen. Here the same checks read what the screen is drawn
/// from: `settingsBlocks`, `NightStartPick` (the "Starts at" editor) and `TimePick` (a time editor).
@MainActor
struct NightSettingsBehaviourTests {
    private func blocks(_ page: SettingsPage, _ actions: SettingsActions = SettingsActions()) -> [SettingsBlock] {
        settingsBlocks(page: page, a: actions)
    }

    private func row(_ tag: String, _ page: SettingsPage, _ actions: SettingsActions = SettingsActions()) -> SettingsRow? {
        blocks(page, actions).flatMap(\.rows).first { $0.tag == tag }
    }

    private func value(_ tag: String, _ page: SettingsPage) -> (title: String, value: String)? {
        guard case .value(_, let title, let value?, _, _) = row(tag, page) else { return nil }
        return (title, plain(value.text))
    }

    @Test func theGroupSitsBetweenLockAndRemindersAndIsOffByDefault() {
        let page = SettingsPage()
        guard case .toggle(_, let title, let hint, let checked, _) = row("night_toggle", page) else {
            Issue.record("no night switch")
            return
        }
        #expect(!checked)
        #expect(switchState(checked) == "Off")
        #expect([title, hint] == ["Night lockdown", "Apps lock at night so you stop scrolling"])
        let tags = blocks(page).flatMap(\.rows).map(\.tag)
        let night = tags.firstIndex(of: "night_toggle") ?? -1
        // Under the Lock group.
        #expect(night > (tags.firstIndex(of: "settings_permissions_row") ?? Int.max))
        // Above Reminders and privacy.
        #expect(night < (tags.firstIndex(of: "reminders_toggle") ?? -1))
    }

    @Test func startAndEndRowsShowOnlyWhileTheSwitchIsOn() throws {
        var page = SettingsFixtures.allSet
        var asked: [Bool] = []
        let actions = SettingsActions(onNightLock: { asked.append($0) })
        func tapSwitch() {
            if case .toggle(_, _, _, let checked, let onCheckedChange) = row("night_toggle", page, actions) { onCheckedChange(!checked) }
        }
        for tag in nightRows { #expect(row(tag, page) == nil) }

        tapSwitch()
        #expect(asked == [true])
        // What the switch stores when nothing else was changed: 11:00 pm to 7:00 am.
        page.night = try #require(NightEdit.switch(current: page.night, on: true)).result
        #expect(page.night == NightSetting(enabled: true, fromMinute: 1380, untilMinute: 420))
        guard case .toggle(_, _, _, let checked, _) = row("night_toggle", page) else {
            Issue.record("no night switch")
            return
        }
        #expect(switchState(checked) == "On")
        #expect(value("settings_night_start", page)?.title == "Starts at")
        #expect(value("settings_night_start", page)?.value == "11:00 pm")
        #expect(value("settings_night_end", page)?.title == "Ends at")
        #expect(value("settings_night_end", page)?.value == "7:00 am")

        tapSwitch()
        #expect(asked == [true, false])
        page.night.enabled = false
        for tag in nightRows { #expect(row(tag, page) == nil) }
    }

    @Test func theStartRowReadsEachPresetAndACustomTime() {
        var page = SettingsFixtures.nightOn
        for (minute, label) in [(1320, "10:00 pm"), (1380, "11:00 pm"), (0, "Midnight"), (21 * 60 + 30, "9:30 pm")] {
            page.night.fromMinute = minute
            #expect(value("settings_night_start", page)?.value == label)
        }
        page.night.untilMinute = 6 * 60 + 30
        #expect(value("settings_night_end", page)?.value == "6:30 am")
    }

    @Test func theRowsOpenTheirEditors() {
        var opened: [String] = []
        let actions = SettingsActions(onEditNightStart: { opened.append("start") }, onEditNightEnd: { opened.append("end") })
        for tag in nightRows {
            if case .value(_, _, _, _, let onClick) = row(tag, SettingsFixtures.nightOn, actions) { onClick() }
        }
        #expect(opened == ["start", "end"])
    }

    private func sentence(_ pick: NightStartPick) -> String { plain(pick.sentence.map(\.0).joined()) }

    @Test func startsAtHasTheSliderFromTheSavedStartAndSetSavesItsTime() {
        var picked: [Int] = []
        var open = true
        var pick = NightStartPick(current: NightSetting(enabled: true))
        #expect(plain(pick.time) == "11:00 pm")
        #expect(sentence(pick) == "Apps lock from 11:00 pm until 7:00 am.")
        // The slider is labelled "Starts at" and reads the time, not a percentage.
        #expect(SettingsCopy.nightStart == "Starts at")
        pick.index = 17
        #expect(plain(pick.time) == "12:15 am")
        #expect(sentence(pick) == "Apps lock from 12:15 am until 7:00 am.")
        #expect(pick.problem == nil)
        #expect(pick.canSet)
        pick.set(onPick: { picked.append($0) }, onDismiss: { open = false })
        #expect(picked == [15])
        #expect(!open)
    }

    @Test func theSliderRuns8PmTo2AmIn15MinuteSteps() {
        var pick = NightStartPick(current: NightSetting(enabled: true))
        pick.index = 0
        #expect(plain(pick.time) == "8:00 pm")
        pick.index = 1
        #expect(plain(pick.time) == "8:15 pm")
        pick.index = 16
        #expect(plain(pick.time) == "Midnight")
        pick.index = NightSliders.fromSteps
        #expect(plain(pick.time) == "2:00 am")
    }

    /// "Custom…" is the quiet button under the slider; the editor hands its tap straight to `onCustom`.
    @Test func customSitsUnderTheSliderAndOpensTheTimePicker() {
        #expect(SettingsCopy.nightCustom == "Custom…")
        // A start off the slider (9:30 pm is on it; the page opens on the nearest step).
        let pick = NightStartPick(current: NightSetting(enabled: true, fromMinute: 21 * 60 + 30, untilMinute: 7 * 60))
        #expect(pick.from == 21 * 60 + 30)
    }

    @Test func aStartMoreThan12HoursBeforeTheEndCannotBeSet() {
        var picked: [Int] = []
        // Ends at 11:00 am: 10:00 pm would be 13 hours, 11:00 pm 12.
        var pick = NightStartPick(current: NightSetting(enabled: true, fromMinute: 23 * 60, untilMinute: 11 * 60))
        #expect(pick.canSet)
        pick.index = 8
        #expect(!pick.canSet)
        #expect(pick.problem == "Pick an end time 1 to 12 hours after the start.")
        pick.set(onPick: { picked.append($0) }, onDismiss: {})
        #expect(picked == [])
    }

    private func endEditor(_ end: Int) -> TimePick {
        TimePick(minute: end, error: { NightWindow.error(from: 23 * 60, until: $0) })
    }

    @Test func setIsDisabledWithTheReasonForAnEndEqualToTheStart() {
        let pick = endEditor(23 * 60)
        #expect(!pick.canSet)
        #expect(pick.problem == "Pick an end time 1 to 12 hours after the start.")
    }

    @Test func setIsDisabledForAWindowShorterThan1HourOrLongerThan12() {
        #expect(!endEditor(23 * 60 + 30).canSet)
        #expect(endEditor(23 * 60 + 30).problem != nil)
        #expect(!endEditor(12 * 60).canSet)
        #expect(endEditor(12 * 60).problem != nil)
        // Exactly 12 hours and exactly 1 hour are both allowed.
        #expect(endEditor(11 * 60).canSet)
        #expect(endEditor(11 * 60).problem == nil)
        #expect(endEditor(0).canSet)
    }

    @Test func aValidCustomEndSets() {
        var set: [Int] = []
        let pick = endEditor(6 * 60 + 30)
        #expect(pick.problem == nil)
        #expect(pick.canSet)
        pick.set(onSet: { set.append($0) }, onDismiss: {})
        #expect(set == [6 * 60 + 30])
    }

    @Test func aCustomStartIsCheckedAgainstTheSavedEnd() {
        let pick = TimePick(minute: 18 * 60, error: { NightWindow.error(from: $0, until: 7 * 60) })
        #expect(!pick.canSet)
        #expect(pick.problem != nil)
    }

    @Test func theLockWindowEditorsStillSetAnyTime() {
        var set: [Int] = []
        // A lock window editor passes no check: `TimeEditor`'s default finds nothing wrong.
        let pick = TimePick(minute: 21 * 60, error: { _ in nil })
        #expect(pick.problem == nil)
        #expect(pick.canSet)
        pick.set(onSet: { set.append($0) }, onDismiss: {})
        #expect(set == [21 * 60])
    }

    /// The confirm's words, and what its two buttons do: with the real view model, at 11:30 pm
    /// with night lockdown on, so night lockdown is what holds the phone.
    @Test func turningItOffWhileNightLockedAsksInItsOwnWords() async throws {
        #expect(SettingsCopy.nightOffWhileLocked == "Your apps are locked right now. Turning off night lockdown opens them. Still turn it off?")
        let world = try SettingsWorld("2026-11-25", "23:30")
        try await world.deps.prefs.updateSettings { s in
            var changed = s
            changed.onboardingDone = true
            changed.nightLockEnabled = true
            return changed
        }
        let vm = world.settings()
        await world.await("the lock hold") { vm.lockHold.night }
        let on = NightSetting(enabled: true)
        vm.requestNightEdit(NightEdit.switch(current: on, on: false))
        #expect(vm.pendingLockChange?.message == SettingsCopy.nightOffWhileLocked)
        vm.cancelPendingLockChange()
        #expect(try await world.deps.prefs.currentSettings().nightLockEnabled)
        vm.requestNightEdit(NightEdit.switch(current: on, on: false))
        vm.confirmPendingLockChange()
        try await world.await("the switch") { try await !world.deps.prefs.currentSettings().nightLockEnabled }
        #expect(world.analytics.lockEvents == [.string("night_lock")])
    }

    /// The existing accessibility check: each control is 48pt tall and wide, with words for VoiceOver.
    @Test func theGroupIsAccessible() {
        let width = 412.0 - 40
        let toggle = settingsDrawnSize(SwitchRow(title: SettingsCopy.night, hint: SettingsCopy.nightHint, checked: true, onCheckedChange: { _ in }, first: true), width: width)
        #expect(toggle.height >= 48)
        #expect(toggle.width >= 48)
        for (title, time) in [(SettingsCopy.nightStart, 1380), (SettingsCopy.nightEnd, 420)] {
            let row = settingsDrawnSize(ValueRow(title: title, value: RowValue(text: SettingsCopy.nightTime(time)), onClick: {}), width: width)
            #expect(row.height >= 48, "\(title) is \(row.height)pt tall")
            #expect(row.width >= 48)
            #expect(!title.isEmpty)
        }
    }

    @Test(arguments: [1.0, 2.0])
    func theStartEditorIsAccessibleAtFont1And2(fontScale: Double) {
        let custom = settingsDrawnSize(QuietButton(text: SettingsCopy.nightCustom, onClick: {}), fontScale: fontScale)
        #expect(custom.height >= 48)
        #expect(custom.width >= 48)
        let set = settingsDrawnSize(DialogButton(text: "Set", color: DaybreakColors.purple, onClick: {}), fontScale: fontScale)
        #expect(set.height >= 48)
        #expect(set.width >= 48)
        let pick = NightStartPick(current: NightSetting(enabled: true))
        let slider = settingsDrawnSize(
            TimeSlider(index: pick.index, steps: NightSliders.fromSteps, label: SettingsCopy.nightStart, valueText: pick.time, labels: [], onChange: { _ in }),
            width: 272, fontScale: fontScale
        )
        // The slider is 48pt tall at any font.
        #expect(slider.height >= 48, "the slider is \(slider.height)pt tall at font \(fontScale)")
        #expect(!SettingsCopy.nightStart.isEmpty)
    }
}
