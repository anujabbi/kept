import Testing
@testable import KeptFeatures

/// Settings in Daybreak at 360 × 640, font scale 1.0 and 2.0, laid beside the goldens
/// `app/src/test/screenshots/settings_360_*`. Also checks the tab fits
/// (see `SettingsShots.everyStateFits`).
@MainActor
struct SettingsNarrowScreenTests {
    private let shots = SettingsShots.narrow

    @Test func settings() throws { try shots.shot("settings", 1) }
    @Test func settingsFont2() throws { try shots.shot("settings", 2) }
    @Test func nightOff() throws { try shots.nightShot(on: false, 1) }
    @Test func nightOffFont2() throws { try shots.nightShot(on: false, 2) }
    @Test func nightOn() throws { try shots.nightShot(on: true, 1) }
    @Test func nightOnFont2() throws { try shots.nightShot(on: true, 2) }
    @Test func settingsEnd() throws { try shots.scrolledShot(1) }
    @Test func settingsEndFont2() throws { try shots.scrolledShot(2) }
    @Test func history() throws { try shots.shot("history", 1) }
    @Test func historyFont2() throws { try shots.shot("history", 2) }
    @Test func historyEnd() throws { try shots.historyEndShot(1) }
    @Test func historyEndFont2() throws { try shots.historyEndShot(2) }
    @Test func exceptions() throws { try shots.shot("exceptions", 1) }
    @Test func exceptionsFont2() throws { try shots.shot("exceptions", 2) }
    @Test func permissionsMissing() throws { try shots.shot("permissions_missing", 1) }
    @Test func permissionsMissingFont2() throws { try shots.shot("permissions_missing", 2) }

    @Test func everyStateFits() { shots.everyStateFits() }
}
