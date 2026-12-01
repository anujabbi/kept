import Testing
@testable import KeptCore

/// Port of `OnboardingLayoutTest.kt`. Onboarding's pure rules (#132): the lock window clamps, the
/// copy, and the two Sprig layouts.
struct OnboardingLayoutTests {
    private typealias Window = LockWindowRules.Window

    private func h(_ hour: Int, _ min: Int = 0) -> Int { hour * 60 + min }

    private func window(_ fromMinute: Int, _ dueMinute: Int) -> LockWindowRules.Window {
        LockWindowRules.Window(fromMinute: fromMinute, dueMinute: dueMinute)
    }

    // Lock window (A11) ------------------------------------------------------------------------

    @Test func theStartNeverGoesBefore6Am() {
        let w = window(h(6), h(21))
        #expect(LockWindowRules.fromEarlier(w) == w)
        #expect(!LockWindowRules.canFromEarlier(w))
        #expect(LockWindowRules.fromEarlier(window(h(6, 15), h(21))).fromMinute == h(6))
    }

    @Test func giveUpStaysAtLeastTwoHoursAfterTheStartFromEitherSide() {
        let w = window(h(10), h(12))
        #expect(LockWindowRules.fromLater(w) == w)
        #expect(LockWindowRules.dueEarlier(w) == w)
        #expect(!LockWindowRules.canFromLater(w))
        #expect(!LockWindowRules.canDueEarlier(w))
        // Half a step of room: the start moves only as far as the gap allows.
        #expect(LockWindowRules.fromLater(window(h(10), h(12, 15))).fromMinute == h(10, 15))
        #expect(LockWindowRules.dueEarlier(window(h(10), h(12, 15))).dueMinute == h(12))
    }

    @Test func walkingEveryButtonToItsEndKeepsTheWindowInsideTheRules() {
        var w = window(h(7), h(21))
        for _ in 0..<60 { w = LockWindowRules.fromLater(w) }
        #expect(w.fromMinute == h(19))
        for _ in 0..<60 { w = LockWindowRules.dueLater(w) }
        #expect(w.dueMinute == h(23, 30))
        for _ in 0..<60 { w = LockWindowRules.fromLater(w) }
        #expect(w == window(h(21, 30), h(23, 30)))
        for _ in 0..<60 {
            w = LockWindowRules.fromEarlier(w)
            w = LockWindowRules.dueEarlier(w)
        }
        #expect(w == window(h(6), h(8)))
    }

    @Test func aStoredWindowOutsideTheBarIsBroughtInsideIt() {
        // A window set in Settings that runs past midnight, or starts before 6 am.
        #expect(LockWindowRules.normalize(fromMinute: h(22), dueMinute: h(1)) == window(h(21, 30), h(23, 30)))
        #expect(LockWindowRules.normalize(fromMinute: h(5), dueMinute: h(9)) == window(h(6), h(9)))
        #expect(LockWindowRules.normalize(fromMinute: h(9), dueMinute: h(10)) == window(h(9), h(11)))
        // Inside the rules: untouched, even off the 30 minute grid.
        #expect(LockWindowRules.normalize(fromMinute: h(6), dueMinute: h(22, 15)) == window(h(6), h(22, 15)))
        #expect(LockWindowRules.normalize(fromMinute: h(7), dueMinute: h(21)) == window(h(7), h(21)))
    }

    @Test func theBarRunsFrom6AmToMidnight() {
        #expect(LockWindowRules.barFraction(h(6)) == 0)
        #expect(LockWindowRules.barFraction(h(5)) == 0)
        #expect(abs(LockWindowRules.barFraction(h(12)) - 1.0 / 3) <= 1e-6)
        #expect(abs(LockWindowRules.barFraction(h(21)) - 5.0 / 6) <= 1e-6)
        #expect(LockWindowRules.barFraction(h(24)) == 1)
    }

    // Copy ---------------------------------------------------------------------------------------

    @Test func timesRead700AmWithANoBreakSpace() {
        #expect(OnboardingCopy.time(h(7)) == "7:00\u{00A0}am")
        #expect(OnboardingCopy.time(h(23, 30)) == "11:30\u{00A0}pm")
        #expect(OnboardingCopy.time(h(12)) == "12:00\u{00A0}pm")
        #expect(!OnboardingCopy.barLabels.contains { $0.contains(" ") })
    }

    @Test func theSentenceNamesBothTimesInBold() {
        let parts = OnboardingCopy.ruleSentence(fromMinute: h(7), dueMinute: h(21))
        #expect(
            parts.map(\.0).joined()
                == "From 7:00\u{00A0}am, everything but the essentials locks until your habits are done. If they are not done by 9:00\u{00A0}pm, apps open and the day is missed."
        )
        #expect(parts.filter(\.1).map(\.0) == ["7:00\u{00A0}am", "9:00\u{00A0}pm"])
    }

    @Test func habitRowsReadAsTheDesign() {
        #expect(OnboardingCopy.habitDetail(proof: .manual, target: 30, unit: "min") == "30 min")
        #expect(OnboardingCopy.habitDetail(proof: .manual, target: 10, unit: "pages") == "10 pages")
        #expect(OnboardingCopy.habitDetail(proof: .photo, target: 1, unit: "photo") == "Photo check-in")
        #expect(OnboardingCopy.habitDetail(proof: .manual, target: 1, unit: "check-in") == "Tap when done")
    }

    @Test func howOftenCopyReadsAsThePlanOn205() {
        #expect(OnboardingCopy.habitsTitle == "What habits will you keep?")
        #expect(OnboardingCopy.cadence(nil) == "Every day")
        #expect(OnboardingCopy.cadence(4) == "4\u{00A0}days\u{00A0}a\u{00A0}week")
        #expect(
            OnboardingCopy.cadenceDescription(title: "Exercise", days: 4) == "Exercise, 4\u{00A0}days\u{00A0}a\u{00A0}week. Change how often"
        )
        #expect(OnboardingCopy.cadenceDescription(title: "Read", days: nil) == "Read, every day. Change how often")
    }

    @Test func theFooterCountsDailyHabitsAndWeeklyGoalsApart() {
        #expect(OnboardingCopy.habitsFooter(daily: 0, weekly: 0) == "Pick at least one")
        #expect(OnboardingCopy.habitsFooter(daily: 0, weekly: 2) == "Set one habit to every day to continue.")
        #expect(OnboardingCopy.habitsFooter(daily: 1, weekly: 0) == "1 daily habit")
        #expect(OnboardingCopy.habitsFooter(daily: 2, weekly: 0) == "2 daily habits")
        #expect(OnboardingCopy.habitsFooter(daily: 1, weekly: 1) == "1 daily habit · 1 weekly goal")
        #expect(OnboardingCopy.habitsFooter(daily: 2, weekly: 3) == "2 daily habits · 3 weekly goals")
    }

    @Test func exceptionsCountLine() {
        #expect(OnboardingCopy.appsOpen(0) == "Everything locks")
        #expect(OnboardingCopy.appsOpen(1) == "1 app stays open")
        #expect(OnboardingCopy.appsOpen(2) == "2 apps stay open")
    }

    // Welcome (A1) -------------------------------------------------------------------------------

    /// The design frame: text ends about 271, the button block is about 110 tall.
    @Test func onTheDesignFrameSprigIs350AndSitsAsTheDesignHasIt() {
        let s = WelcomeLayout.spec(screenW: 390, screenH: 844, textBottomDp: 271, buttonsDp: 110)
        #expect(s.pageDp == 844)
        #expect(s.crestDp == 844 - 36 - 110 - 58)
        #expect(s.sprigDp == 350)
        #expect(s.sprigLeftDp == 20)
        #expect(s.sprigTopDp >= 271 + Double(WelcomeLayout.textGapDp), "Sprig clears the text")
    }

    @Test func sprigsBottomIsUnderTheHillAtBothLowerCornersAtEveryWidth() {
        for w in [320.0, 360, 390, 412, 480] {
            for hgt in [640.0, 844, 915] {
                let s = WelcomeLayout.spec(screenW: w, screenH: hgt, textBottomDp: 271, buttonsDp: 110)
                let bottom = s.sprigTopDp + s.sprigDp
                #expect(bottom >= s.crestDp + Double(WelcomeLayout.sprigBelowCrestDp), "\(w)×\(hgt)")
                for x in [s.sprigLeftDp, s.sprigLeftDp + s.sprigDp] {
                    #expect(bottom >= HillEdge.topDp(crestDp: s.crestDp, screenDp: w, x: x) + 1.9, "\(w)×\(hgt) at \(x)")
                }
                #expect(abs(s.sprigLeftDp + s.sprigDp / 2 - w / 2) < 0.01, "\(w)×\(hgt): Sprig is centred")
                #expect(s.sprigLeftDp >= 19.99, "\(w)×\(hgt): 20dp from each side")
            }
        }
    }

    @Test func aShortScreenShrinksSprigToFitBetweenTheTextAndTheHill() {
        let s = WelcomeLayout.spec(screenW: 360, screenH: 640, textBottomDp: 271, buttonsDp: 110)
        #expect(s.pageDp == 640)
        #expect((Double(WelcomeLayout.sprigMinDp)...349).contains(s.sprigDp))
        #expect(s.sprigTopDp >= 271 + Double(WelcomeLayout.textGapDp) - 0.01)
    }

    @Test func whenEvenTheSmallestSprigDoesNotFitThePageGrowsInstead() {
        let s = WelcomeLayout.spec(screenW: 360, screenH: 592, textBottomDp: 460, buttonsDp: 160)
        #expect(s.pageDp > 592)
        #expect(s.sprigDp >= Double(WelcomeLayout.sprigMinDp))
        #expect(s.sprigTopDp >= 460 + Double(WelcomeLayout.textGapDp) - 0.01)
    }

    // How Sprig works (A14) ---------------------------------------------------------------------

    @Test func readyWidthsComeFromTheScreenAndNeverTouch() {
        for w in [320, 360, 390, 412] {
            let x = ReadySprig.widths(w)
            #expect(ReadySprig.textSideDp + x.textDp + ReadySprig.gapDp + x.sprigDp + ReadySprig.sprigEndDp <= w, "\(w)")
        }
        #expect(ReadySprig.widths(412) == ReadySprig.Widths(textDp: 170, sprigDp: 190))
        #expect(ReadySprig.widths(320).sprigDp == ReadySprig.sprigMinDp)
    }

    @Test func readySprigKeepsTheDesigns30dpUnderTheCrestAndSitsBehindTheHill() {
        #expect(ReadySprig.crestDp(96 + 70) == ReadySprig.designCrestDp)
        #expect(ReadySprig.crestDp(96 + 250) == 96 + 250 + 12)
        for w in [360, 390, 412] {
            let x = ReadySprig.widths(w)
            let top = ReadySprig.sprigTopDp(crestDp: 252, sprigDp: x.sprigDp, screenDp: w)
            let bottom = top + x.sprigDp
            #expect(bottom >= 252 + 30)
            let right = Double(w - ReadySprig.sprigEndDp)
            for edge in [right - Double(x.sprigDp), right] {
                #expect(Double(bottom) >= HillEdge.topDp(crestDp: 252, screenDp: Double(w), x: edge) + 1.9, "\(w) at \(edge)")
            }
        }
    }
}
