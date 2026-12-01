import Testing
@testable import KeptCore

/// Port of `HomeLayoutTest.kt`.
struct HomeLayoutTests {
    @Test func roomyForOneToThreeHabitsCompactFromFourToTen() {
        for n in 0...3 { #expect(HomeLayout.forHabitCount(n) == .roomy, "\(n) habits") }
        for n in 4...10 { #expect(HomeLayout.forHabitCount(n) == .compact, "\(n) habits") }
    }

    @Test func headlineWordsOneToTen() {
        let words = ["One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]
        for (i, w) in words.enumerated() {
            let left = i + 1
            #expect(HomeCopy.headline(total: 10, done: 10 - left, keptOnTime: false) == "\(w) to go.")
        }
        #expect(HomeCopy.headline(total: 2, done: 1, keptOnTime: false) == "One to go.")
        #expect(HomeCopy.headline(total: 2, done: 0, keptOnTime: false) == "Two to go.")
    }

    @Test func promiseKeptOnlyWhenFinishedInTime() {
        #expect(HomeCopy.headline(total: 2, done: 2, keptOnTime: true) == "Promise kept.")
        #expect(HomeCopy.headline(total: 2, done: 2, keptOnTime: false) == "Too late to count.")
    }

    @Test func lineUnderTheHeadline() {
        #expect(
            HomeCopy.line(total: 2, done: 0, giveUp: "9:00 pm", pastDue: false, breakActive: false)
                == "Apps unlock when you finish, or at 9:00\u{00A0}pm."
        )
        #expect(HomeCopy.line(total: 2, done: 2, giveUp: "9:00 pm", pastDue: false, breakActive: false) == "Apps are open. See you tomorrow.")
        #expect(HomeCopy.line(total: 2, done: 2, giveUp: "9:00 pm", pastDue: true, breakActive: false) == "Apps are open. See you tomorrow.")
        #expect(HomeCopy.line(total: 2, done: 1, giveUp: "9:00 pm", pastDue: true, breakActive: false) == "Apps are open. Today won't count.")
        #expect(
            HomeCopy.line(total: 2, done: 1, giveUp: "9:00 pm", pastDue: false, breakActive: true)
                == "Lock paused for a break. Apps lock again soon."
        )
    }

    @Test func habitDetail() {
        #expect(HomeCopy.habitDetail(target: 30, unit: "min") == "30 min")
        #expect(HomeCopy.habitDetail(target: 10, unit: "pages") == "10 pages")
        #expect(HomeCopy.habitDetail(target: 1, unit: "") == "Once a day")
        #expect(HomeCopy.habitDetail(target: 1, unit: "times") == "Once a day")
        #expect(HomeCopy.habitDetail(target: 1, unit: "glass") == "1 glass")
    }

    @Test func homesCrestSitsAt156ForAShortHeadlineAndMovesDownForTallText() {
        #expect(HomeSprig.homeCrestDp(140) == 156)
        #expect(HomeSprig.homeCrestDp(300) == 312)
    }

    @Test func homesSprigShowsItsFaceWithNothingDoneAndRises34dpItsBottomAlwaysUnderTheCrest() {
        #expect(HomeSprig.homeTopDp(crestDp: 156, done: 0, total: 2) == 56)
        #expect(HomeSprig.homeTopDp(crestDp: 156, done: 1, total: 2) == 39)
        #expect(HomeSprig.homeTopDp(crestDp: 156, done: 2, total: 2) == 22)
        for total in 1...10 {
            for done in 0...total {
                #expect(HomeSprig.homeTopDp(crestDp: 156, done: done, total: total) + HomeSprig.homeSprigDp >= 156 + 16)
            }
        }
    }

    @Test func homesSprigIs150dpAndTheHeadlineColumnTakesTheRest() {
        #expect(HomeSprig.homeWidths(412) == HomeSprig.CompactWidths(textDp: 220, sprigDp: 150))
        #expect(HomeSprig.homeWidths(360) == HomeSprig.CompactWidths(textDp: 168, sprigDp: 150))
        for w in 320...480 {
            let widths = HomeSprig.homeWidths(w)
            let (text, sprig) = (widths.textDp, widths.sprigDp)
            #expect(
                HomeSprig.textSideDp + text + HomeSprig.compactGapDp <= w - HomeSprig.compactSprigEndDp - sprig,
                "\(w): text ends \(HomeSprig.textSideDp + text)"
            )
        }
    }

    @Test func compactWidthsNeverLetTheHeadlineColumnReachSprig() {
        for w in 320...480 {
            let widths = HomeSprig.compactWidths(w)
            let (text, sprig) = (widths.textDp, widths.sprigDp)
            let textEnd = HomeSprig.textSideDp + text
            let sprigStart = w - HomeSprig.compactSprigEndDp - sprig
            #expect(textEnd + HomeSprig.compactGapDp <= sprigStart, "\(w): text ends \(textEnd), Sprig starts \(sprigStart)")
            #expect((1...180).contains(text), "\(w): text \(text)")
            #expect((HomeSprig.compactSprigMinDp...180).contains(sprig), "\(w): sprig \(sprig)")
        }
    }

    @Test func compactWidthsKeepTheDesignWhereThereIsRoomAndShrinkSprigFirst() {
        #expect(HomeSprig.compactWidths(412) == HomeSprig.CompactWidths(textDp: 180, sprigDp: 180))
        #expect(HomeSprig.compactWidths(390) == HomeSprig.CompactWidths(textDp: 180, sprigDp: 168))
        #expect(HomeSprig.compactWidths(360) == HomeSprig.CompactWidths(textDp: 168, sprigDp: 150))
    }
}
