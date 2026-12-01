import SwiftUI
import Testing
@testable import KeptUI

/// `fitLongestWord` has no test class of its own on Android (the screens' word-break tests cover
/// it); these pin the rule.
struct TextFitTests {
    private let style = DaybreakType.headline

    @Test func aHeadlineWhoseWordsFitIsLeftAlone() {
        #expect(fitLongestWord(text: "Habits first.", style: style, width: 364) == style)
        #expect(fitLongestWord(text: "", style: style, width: 10) == style)
        #expect(fitLongestWord(text: "   ", style: style, width: 10) == style)
    }

    @Test func aLongWordStepsTheSizeDownUntilItFits() {
        let word = "Extraordinarily"
        let width = style.width(text: word) * 0.7
        let fitted = fitLongestWord(text: "An \(word) long word", style: style, width: width)
        #expect(fitted.fontSize < style.fontSize && fitted.fontSize >= style.fontSize * minFit)
        // Size and line height shrink together.
        #expect(abs(fitted.lineHeight / fitted.fontSize - style.lineHeight / style.fontSize) < 1e-9)
        #expect(fitted.width(text: word) <= width)
        // And it is the largest size that fits, to the search's precision (12 halvings of 0.65).
        let next = fitted.copy(fontSize: fitted.fontSize * 1.002, lineHeight: fitted.lineHeight * 1.002)
        #expect(next.width(text: word) > width)
    }

    @Test func aWordTooLongForTheSmallestSizeKeepsShrinking() {
        let word = "Pneumonoultramicroscopicsilicovolcanoconiosis"
        let fitted = fitLongestWord(text: word, style: style, width: 120)
        #expect(fitted.fontSize < style.fontSize * minFit)
        #expect(fitted.width(text: word) <= 120)
    }

    @Test func wordsAreMeasuredAtTheFontScale() {
        let word = "Instagram"
        let width = style.width(text: word) + 1
        #expect(fitLongestWord(text: word, style: style, width: width) == style)
        let scaled = fitLongestWord(text: word, style: style, width: width, fontScale: 2)
        #expect(scaled.fontSize < style.fontSize)
        #expect(scaled.width(text: word, fontScale: 2) <= width)
    }

    /// A non-breaking space keeps two words together, as it does on Android.
    @Test func aNonBreakingSpaceJoinsWords() {
        let joined = "30\u{00A0}minutes"
        let width = style.width(text: "minutes") + 1
        #expect(fitLongestWord(text: "30 minutes", style: style, width: width) == style)
        #expect(fitLongestWord(text: joined, style: style, width: width).fontSize < style.fontSize)
    }
}
