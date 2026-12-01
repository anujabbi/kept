import Testing
@testable import KeptCore

/// Port of `SettingsLayoutTest.kt`.
struct SettingsLayoutTests {
    private func plain(_ s: String) -> String { s.plain(SettingsCopy.nbsp) }

    @Test func rowValuesReadAsInTheDesign() {
        #expect(plain(SettingsCopy.time(7 * 60)) == "7:00 am")
        #expect(plain(SettingsCopy.time(21 * 60)) == "9:00 pm")
        #expect(plain(SettingsCopy.exceptions(2)) == "2 apps")
        #expect(plain(SettingsCopy.exceptions(1)) == "1 app")
        #expect(plain(SettingsCopy.exceptions(0)) == "0 apps")
        #expect(plain(SettingsCopy.minutes(30)) == "30 min")
        #expect(plain(SettingsCopy.bestStreak(12)) == "Best streak 12")
    }

    /// Values sit on one line beside a title; their spaces never break.
    @Test func valuesAndHistoryCellsUseNoBreakSpaces() {
        let values = [
            SettingsCopy.time(7 * 60), SettingsCopy.exceptions(2), SettingsCopy.minutes(15), SettingsCopy.permissions(2),
            SettingsCopy.bestStreak(3), SettingsCopy.habitsDone(done: 1, total: 2), SettingsCopy.date(LocalDate.of(2026, 9, 29)),
        ] + RecapOutcome.allCases.map(SettingsCopy.outcome)
        for v in values {
            #expect(!v.contains(" "), "\"\(v)\" has a breaking space")
        }
    }

    @Test func historyLineAndCells() {
        #expect(SettingsCopy.historyLine(12) == "Your last 14 days. Best streak: 12 days.")
        #expect(SettingsCopy.historyLine(1) == "Your last 14 days. Best streak: 1 day.")
        #expect(SettingsCopy.historyLine(0) == "Your last 14 days. Best streak: 0 days.")
        #expect(plain(SettingsCopy.habitsDone(done: 2, total: 2)) == "2 of 2")
        #expect(plain(SettingsCopy.date(LocalDate.of(2026, 9, 29))) == "Tue 29 Sep")
        #expect(plain(SettingsCopy.date(LocalDate.of(2026, 9, 16))) == "Wed 16 Sep")
    }

    @Test func theTitleGetsTheRoomBesideSprig() {
        // 390 − 24 − 14 − 130 − 8.
        #expect(SettingsSky.titleWidthDp(390) == 214)
        #expect(SettingsSky.titleWidthDp(360) == 184)
        #expect(SettingsSky.titleWidthDp(412) == 236)
    }

    @Test func aTallerTitleMovesTheCrestDown() {
        #expect(SettingsSky.crestDp(104) == 142)
        #expect(SettingsSky.crestDp(130) == 142)
        #expect(SettingsSky.crestDp(148) == 160)
    }

    /// At the design's 390dp Sprig keeps its place: top 34, bottom 22 under the crest.
    @Test func sprigSitsWhereTheDesignPutsIt() {
        #expect(SettingsSky.sprigTopDp(crestDp: 142, screenDp: 390) == 34)
    }

    @Test func aValueGoesUnderTheTitleOnlyWhenTheyDoNotFitSideBySide() {
        #expect(SettingsRowFit.sideBySide(titleDp: 60, hintWordDp: 0, trailingDp: 80, innerDp: 320))
        #expect(SettingsRowFit.sideBySide(titleDp: 228, hintWordDp: 0, trailingDp: 80, innerDp: 320))
        #expect(!SettingsRowFit.sideBySide(titleDp: 229, hintWordDp: 0, trailingDp: 80, innerDp: 320))
        #expect(!SettingsRowFit.sideBySide(titleDp: 60, hintWordDp: 240, trailingDp: 80, innerDp: 320))
    }
}
