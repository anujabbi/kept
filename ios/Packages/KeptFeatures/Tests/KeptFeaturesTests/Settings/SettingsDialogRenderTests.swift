import KeptCore
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// The Settings dialogs over the tab, drawn to `ios_dialog_*.png` to hold beside the reference
/// phone's captures (`docs/ios/phase0/shots/settings_dialog_*.png` and
/// `settings_lock_change_confirm.png`). Android has no goldens of these that show the real look:
/// Robolectric draws a dialog as a full-width window with no scrim and no rounded card.
///
/// On a Mac the time editor shows the time as text where the iPhone shows its wheel picker.
@MainActor
struct SettingsDialogRenderTests {
    private func over(_ page: SettingsPage, @ViewBuilder dialog: () -> some View) -> some View {
        ZStack {
            SettingsFrame(page)
            dialog()
        }
    }

    @Test(arguments: [1.0, 2.0])
    func lockChangeConfirm(fontScale: Double) throws {
        try SettingsCompare.look("dialog_lock_change_confirm_font\(fontScale)", fontScale: fontScale) {
            over(SettingsFixtures.nightOn) { LockChangeConfirm(message: SettingsCopy.lockFromWhileLocked, onConfirm: {}, onCancel: {}) }
        }
    }

    @Test func breakLength() throws {
        try SettingsCompare.look("dialog_break_length") {
            over(SettingsFixtures.allSet) { BreakLengthEditor(current: 30, onDismiss: {}, onPick: { _ in }) }
        }
    }

    @Test(arguments: [1.0, 2.0])
    func nightStart(fontScale: Double) throws {
        try SettingsCompare.look("dialog_night_start_font\(fontScale)", fontScale: fontScale) {
            over(SettingsFixtures.nightOn) { NightStartEditor(current: NightSetting(enabled: true), onDismiss: {}, onCustom: {}, onPick: { _ in }) }
        }
    }

    /// Ends at 11:00 am: a 10:00 pm start would be 13 hours, so Set is off and the reason shows.
    @Test func nightStartTooLong() throws {
        try SettingsCompare.look("dialog_night_start_too_long") {
            over(SettingsFixtures.nightOn) {
                NightStartEditor(current: NightSetting(enabled: true, fromMinute: 22 * 60, untilMinute: 11 * 60), onDismiss: {}, onCustom: {}, onPick: { _ in })
            }
        }
    }

    @Test func timeEditor() throws {
        try SettingsCompare.look("dialog_time_picker") {
            over(SettingsFixtures.nightOn) { TimeEditor(title: SettingsCopy.nightStart, minute: 23 * 60, onDismiss: {}, onSet: { _ in }) }
        }
        try SettingsCompare.look("dialog_time_picker_error") {
            over(SettingsFixtures.nightOn) {
                TimeEditor(title: SettingsCopy.nightEnd, minute: 23 * 60, onDismiss: {}, error: { NightWindow.error(from: 23 * 60, until: $0) }, onSet: { _ in })
            }
        }
    }

    @Test func deleteGoalConfirm() throws {
        try SettingsCompare.look("dialog_delete_goal") {
            ZStack {
                PromisePage(initial: PromiseFixtures.exercise, limits: PromiseLimits(), onDone: { _, _ in }, onClose: {})
                DeleteGoalConfirm(message: WeeklyGoalCopy.deleteBody(name: "Exercise", days: 4), onConfirm: {}, onCancel: {})
            }
        }
    }
}
