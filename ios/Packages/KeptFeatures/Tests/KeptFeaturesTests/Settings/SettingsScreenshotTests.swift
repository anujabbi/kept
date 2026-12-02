import Testing
@testable import KeptFeatures

/// Settings in Daybreak (`A7-Settings`, `A15-History`, `A12-Exceptions-settings`,
/// `A13-Permissions-settings`) at 412 × 915, font scale 1.0 and 2.0: the tab all set and with
/// permissions off, the tab scrolled to its end, History with every outcome and empty, What stays
/// open, and Permissions all granted and with one missing. Each is drawn and laid beside the
/// golden `app/src/test/screenshots/settings_*` (see `SettingsCompare`). Also checks the tab fits
/// (see `SettingsShots.everyStateFits`).
@MainActor
struct SettingsScreenshotTests {
    private let shots = SettingsShots.wide

    @Test func settings() throws { try shots.shot("settings", 1) }
    @Test func settingsFont2() throws { try shots.shot("settings", 2) }
    @Test func settingsMissing() throws { try shots.shot("settings_missing", 1) }
    @Test func nightOff() throws { try shots.nightShot(on: false, 1) }
    @Test func nightOffFont2() throws { try shots.nightShot(on: false, 2) }
    @Test func nightOn() throws { try shots.nightShot(on: true, 1) }
    @Test func nightOnFont2() throws { try shots.nightShot(on: true, 2) }
    @Test func settingsEnd() throws { try shots.scrolledShot(1) }
    @Test func settingsEndFont2() throws { try shots.scrolledShot(2) }
    @Test func signInError() throws { try shots.signInShot(1) }
    @Test func signInErrorFont2() throws { try shots.signInShot(2) }
    @Test func accountSignedIn() throws { try shots.accountShot(1) }
    @Test func accountSignedInFont2() throws { try shots.accountShot(2) }
    @Test func signOutConfirm() throws { try shots.signOutConfirmShot(1) }
    @Test func signOutConfirmFont2() throws { try shots.signOutConfirmShot(2) }
    @Test func deleteConfirm() throws { try shots.deleteConfirmShot(1) }
    @Test func deleteConfirmFont2() throws { try shots.deleteConfirmShot(2) }
    @Test func deleteFailed() throws { try shots.deleteLineShot(failed: true, 1) }
    @Test func deleted() throws { try shots.deleteLineShot(failed: false, 1) }
    @Test func history() throws { try shots.shot("history", 1) }
    @Test func historyFont2() throws { try shots.shot("history", 2) }
    @Test func historyWeekly() throws { try shots.shot("history_weekly", 1) }
    @Test func historyWeeklyFont2() throws { try shots.shot("history_weekly", 2) }
    @Test func historyEnd() throws { try shots.historyEndShot(1) }
    @Test func historyEndFont2() throws { try shots.historyEndShot(2) }
    @Test func historyEmpty() throws { try shots.shot("history_empty", 1) }
    @Test func historyEmptyFont2() throws { try shots.shot("history_empty", 2) }
    @Test func exceptions() throws { try shots.shot("exceptions", 1) }
    @Test func exceptionsFont2() throws { try shots.shot("exceptions", 2) }
    @Test func permissionsAll() throws { try shots.shot("permissions_all", 1) }
    @Test func permissionsAllFont2() throws { try shots.shot("permissions_all", 2) }
    @Test func permissionsMissing() throws { try shots.shot("permissions_missing", 1) }
    @Test func permissionsMissingFont2() throws { try shots.shot("permissions_missing", 2) }

    @Test func everyStateFits() { shots.everyStateFits() }
}
