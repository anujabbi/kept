import Testing
@testable import KeptCore

/// The `SettingsRowFit` test of the Android `SettingsLayoutTest`.
struct SettingsRowFitTests {
    @Test func aValueGoesUnderTheTitleOnlyWhenTheyDoNotFitSideBySide() {
        #expect(SettingsRowFit.sideBySide(titleDp: 60, hintWordDp: 0, trailingDp: 80, innerDp: 320))
        #expect(SettingsRowFit.sideBySide(titleDp: 228, hintWordDp: 0, trailingDp: 80, innerDp: 320))
        #expect(!SettingsRowFit.sideBySide(titleDp: 229, hintWordDp: 0, trailingDp: 80, innerDp: 320))
        #expect(!SettingsRowFit.sideBySide(titleDp: 60, hintWordDp: 240, trailingDp: 80, innerDp: 320))
    }
}
