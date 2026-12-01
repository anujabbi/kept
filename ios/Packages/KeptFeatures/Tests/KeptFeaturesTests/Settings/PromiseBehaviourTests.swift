import KeptCore
import KeptUI
import SwiftUI
import Testing
@testable import KeptFeatures

/// The promise (#218): the sentence and its blanks, every list and its values, "Something else…",
/// the days list's limits, Done with Sprig's cheer, and what VoiceOver hears. Which store a promise
/// goes to from Settings is in `PromiseSettingsTests`.
///
/// The Android tests tap the drawn page. Here the same taps go to `PromisePageModel`, which the
/// page is drawn from and which every tap on the page goes through.
@MainActor
struct PromiseBehaviourTests {
    private final class Seen {
        var saved: [PromiseDraft] = []
        var closed = 0
    }

    private let seen = Seen()

    private func show(_ initial: PromiseDraft, _ limits: PromiseLimits = PromiseLimits(), remove: PromiseRemove? = nil) -> PromiseDriver {
        PromiseDriver(
            initial: initial, limits: limits, remove: remove,
            onDone: { d, done in
                self.seen.saved.append(d)
                done()
            },
            onClose: { self.seen.closed += 1 }
        )
    }

    @Test func exerciseReadsAsTheIssueAndEveryBlankOpensItsList() {
        let page = show(PromiseFixtures.exercise)
        #expect(page.sentence == "I will exercise for 30 minutes, 4 days a week.")
        #expect(page.model.draft.line == "Week starts on Sunday.")
        #expect(page.labels(.activity) == ["Exercise", "Read", "Practice", "Study", "Tidy room", "Something else…"])
        #expect(page.labels(.amount) == ["5", "10", "15", "20", "30", "45", "60", "90"])
        #expect(page.labels(.unit) == ["minutes", "pages", "times", "glasses"])
        #expect(page.labels(.days) == ["Every day", "6 days a week", "5 days a week", "4 days a week", "3 days a week", "2 days a week", "1 day a week"])
        for blank in PromiseBlank.allCases {
            page.open(blank)
            #expect(page.model.open == blank)
            page.open(blank)
            #expect(page.model.open == nil)
        }
        #expect(PromiseCopy.label == "Your promise")
        #expect(PromiseCopy.cancel == "Cancel")
    }

    @Test func readReadsEveryDayWithNoLineAndItsListsFitPages() {
        let page = show(PromiseFixtures.read)
        #expect(page.sentence == "I will read 10 pages, every day.")
        #expect(page.model.draft.line == nil)
        #expect(page.labels(.amount) == ["5", "10", "20", "30", "50"])
    }

    @Test func timesAndGlassesOffer1To10AndTheJoiningWordFollowsTheUnit() {
        let page = show(PromiseFixtures.read)
        page.pick(.unit, "times")
        #expect(page.sentence == "I will read 1 time, every day.")
        #expect(page.labels(.amount) == (1...10).map(String.init))
        page.pick(.unit, "glasses")
        #expect(page.sentence == "I will read 8 glasses, every day.")
        #expect(page.labels(.amount) == (1...10).map(String.init))
        page.pick(.unit, "min")
        #expect(page.sentence == "I will read for 20 minutes, every day.")
    }

    @Test func pickingFromEachListChangesTheSentenceAndDoneSavesWhatItReads() {
        let page = show(PromiseFixtures.exercise)
        page.pick(.activity, "Practice")
        page.pick(.amount, "45")
        page.pickDays(2)
        #expect(page.sentence == "I will practice for 45 minutes, 2 days a week.")
        page.doneWithoutClosing()
        #expect(seen.saved == [PromiseDraft(activity: "Practice", target: 45, unit: "min", days: 2)])
        // The lists no longer open while Sprig cheers.
        page.open(.days)
        #expect(page.model.open == nil)
    }

    @Test func somethingElseTurnsTheActivityIntoAFieldAndSavesTheTypedName() {
        let page = show(PromiseFixtures.exercise)
        let somethingElse = page.option(.activity, "something_else")
        #expect(somethingElse?.label == "Something else…")
        #expect(somethingElse?.hint == "type your own")
        page.pick(.activity, "something_else")
        #expect(page.model.typing)
        #expect(!page.canDone)
        page.model.onType("swim")
        #expect(page.sentence == "I will swim for 30 minutes, 4 days a week.")
        #expect(page.canDone)
        page.doneWithoutClosing()
        #expect(seen.saved.count == 1)
        #expect(seen.saved.first?.name == "Swim")
        // Sprig is cheering.
        #expect(page.model.cheering)
    }

    @Test func atThreeWeeklyGoalsTheWeeklyChoicesAreOffWithTheLimitLine() {
        let page = show(PromiseFixtures.meditate, PromiseFixtures.atLimit)
        page.open(.days)
        #expect(page.option(.days, "days_0")?.enabled == true)
        #expect(page.option(.days, "days_0")?.selected == true)
        for n in 1...6 { #expect(page.option(.days, "days_\(n)")?.enabled == false) }
        #expect(page.limits.line == WeeklyGoalCopy.limitReached)
        page.pickDays(4)
        #expect(page.sentence == "I will meditate for 20 minutes, every day.")
    }

    @Test func aNewPromiseOpeningOnAChoiceThatIsOffTakesTheOtherKind() {
        let page = show(PromiseFixtures.exercise, PromiseFixtures.atLimit)
        #expect(page.sentence == "I will exercise for 30 minutes, every day.")
    }

    /// The page closes by itself once the cheer has run: `PromisePage` waits `promiseCheerMs` and
    /// then closes through the model, which is the close driven here.
    @Test func doneLeavesTheTextSprigCheersAndThePageClosesAfterAboutASecondAndAHalf() {
        let page = show(PromiseFixtures.exercise)
        page.doneWithoutClosing()
        // Sprig is up, and Done (hidden with the footer while Sprig cheers) takes no more taps.
        #expect(page.model.cheering)
        page.doneWithoutClosing()
        #expect(seen.saved.count == 1)
        // The text stays as it is.
        #expect(page.sentence == "I will exercise for 30 minutes, 4 days a week.")
        #expect(promiseCheerMs == 1_500)
        #expect(seen.closed == 0)
        page.cheerEnds()
        #expect(seen.closed == 1)
        #expect(seen.saved.count == 1)
    }

    @Test func cancelAndBackCloseWithoutSavingAndBackClosesAnOpenListFirst() {
        let page = show(PromiseFixtures.exercise)
        page.open(.unit)
        page.model.back { self.seen.closed += 1 }
        #expect(page.model.open == nil)
        #expect(seen.closed == 0)
        page.model.back { self.seen.closed += 1 }
        #expect(seen.closed == 1)
        page.cancel()
        // Closes once.
        #expect(seen.closed == 1)
        #expect(seen.saved.isEmpty)
    }

    @Test func editOffersRemoveAndTheLastHabitSaysWhyItCannotGo() {
        var removed = 0
        func page(allowed: Bool) -> PromiseDriver {
            show(
                PromiseFixtures.read, PromiseLimits.savedHabit(daily: allowed ? 2 : 1, weekly: 0),
                remove: PromiseRemove(label: HabitsCopy.remove, allowed: allowed, note: HabitsCopy.keepOne) { removed += 1 }
            )
        }
        #expect(HabitsCopy.remove == "Remove habit")
        page(allowed: true).tapRemove()
        #expect(removed == 1)
        // The last habit: no Remove, and the note says why.
        let last = page(allowed: false)
        last.tapRemove()
        #expect(removed == 1)
        #expect(HabitsCopy.keepOne == "Keep at least one habit. Remove this one after adding another.")
        last.open(.days)
        #expect(last.option(.days, "days_3")?.enabled == false)
        // The last every-day habit cannot become weekly either (#236).
        #expect(last.limits.line == "Keep at least one habit every day.")
    }

    @Test(arguments: [1.0, 2.0])
    func talkbackReadsEachBlankAsAButtonWithItsValueAtFont1And2(fontScale: Double) {
        let page = show(PromiseFixtures.exercise)
        var values: [PromiseBlank: String] = [:]
        for part in page.model.draft.parts {
            if case .blank(let blank, let value, _) = part { values[blank] = plain(value) }
        }
        #expect(values == [.activity: "exercise", .amount: "30", .unit: "minutes", .days: "4 days a week"])
        for (blank, value) in values {
            // The blank as the page draws it: at least 48 by 48, and as wide as its whole value.
            let size = settingsDrawnSize(BlankButton(blank: blank, value: value, open: false, onClick: {}), fontScale: fontScale)
            #expect(size.height >= 48, "\(blank) at font \(fontScale) is \(size.height)pt tall")
            #expect(size.width >= 48, "\(blank) at font \(fontScale) is \(size.width)pt wide")
            #expect(size.width >= PromiseShots.sentenceStyle.width(text: value, fontScale: fontScale).rounded(.down), "\(blank) at font \(fontScale) is cut off")
        }
    }

    @Test func pickingAPresetAfterSomethingElseTurnsTheFieldBackIntoABlank() {
        let page = show(PromiseFixtures.exercise)
        page.pick(.activity, "something_else")
        #expect(page.model.typing)
        page.pick(.activity, "Exercise")
        #expect(!page.model.typing)
        guard case .blank(_, let value, _)? = page.model.draft.parts.first(where: { if case .blank(.activity, _, _) = $0 { true } else { false } }) else {
            Issue.record("no activity blank")
            return
        }
        #expect(value == "exercise")
        #expect(page.sentence == "I will exercise for 30 minutes, 4 days a week.")
    }

    @Test func aDoubleTapOnDoneSavesOnceAndClosesOnce() {
        let page = show(PromiseFixtures.exercise)
        page.doneWithoutClosing()
        page.doneWithoutClosing()
        // Done is hidden while Sprig cheers; Cancel no longer closes a saved promise twice.
        page.cancel()
        #expect(seen.closed == 0)
        page.cheerEnds()
        #expect(seen.saved.count == 1)
        #expect(seen.closed == 1)
    }

    @Test func removeCanBeAskedAgainButNotAfterDone() {
        var removes = 0
        let page = show(
            PromiseFixtures.read, PromiseLimits.savedHabit(daily: 2, weekly: 0),
            remove: PromiseRemove(label: HabitsCopy.remove, allowed: true) { removes += 1 }
        )
        // A cancelled lock-window confirm leaves the page open, so Remove still answers.
        page.tapRemove()
        page.tapRemove()
        #expect(removes == 2)
        page.doneWithoutClosing()
        page.tapRemove()
        // Nothing after the promise is saved.
        #expect(removes == 2)
    }
}
