// Port of the `SettingsRowFit` object in core/domain/SettingsLayout.kt.

/// Where a Settings row puts its value. Side by side with the title only when the whole title
/// fits on one line beside the value and chevron, and no word of the hint is wider than that
/// room (the onboarding stepper rule, QA on PR #147); otherwise the value goes under the text, so
/// no title is split inside a word at a large font on a narrow screen.
public enum SettingsRowFit {
    public static func sideBySide(titleDp: Double, hintWordDp: Double, trailingDp: Double, innerDp: Double, gapDp: Double = 12) -> Bool {
        max(titleDp, hintWordDp) + gapDp + trailingDp <= innerDp
    }
}
