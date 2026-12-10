import KeptCore
import os
import Testing
@testable import KeptData

/// Port of `ReviewPrompterTest`. The review flow behind the two moments (issue #270), with a
/// counting requester and the real preferences: each moment asks at most once ever, never while
/// KEPT is covered, onboarding or a moment's overlay is up, and a failing flow is swallowed.
struct ReviewPrompterTests {
    private let prefs: KeptPreferences

    /// Counts requests; `fail` makes the request itself fail.
    private final class Counting: ReviewRequesting {
        struct NotThere: Error {}

        private let count = OSAllocatedUnfairLock(initialState: 0)
        private let fail: Bool

        init(fail: Bool = false) { self.fail = fail }

        var requested: Int { count.withLock { $0 } }

        func requestReview() async throws {
            count.withLock { $0 += 1 }
            if fail { throw NotThere() }
        }
    }

    init() async throws {
        prefs = KeptGraph(database: try .inMemory()).prefs
        try await prefs.updateSettings { var s = $0; s.onboardingDone = true; return s }
    }

    @Test func theFirstKeptDayAsksOnceAndALaterOneDoesNot() async throws {
        let store = Counting()
        let prompter = ReviewPrompter(prefs: prefs, requester: store)
        await prompter.ask(moment: ReviewPrompt.keptDay, covered: false, overlayShowing: false)
        #expect(store.requested == 1, "the sheet is requested")
        await prompter.ask(moment: ReviewPrompt.keptDay, covered: false, overlayShowing: false)
        #expect(store.requested == 1, "a later kept day does not ask again")
    }

    @Test func eachNewFormAsksOnceAndARegainedOneDoesNot() async throws {
        let store = Counting()
        let prompter = ReviewPrompter(prefs: prefs, requester: store)
        for form in [SprigForm.bud, .bloom, .thicket, .grove, .ancient, .celestial] {
            await prompter.ask(moment: ReviewPrompt.formKey(form), covered: false, overlayShowing: false)
        }
        #expect(store.requested == 6, "one per form")
        // Streak lost, Bud and Bloom reached again.
        await prompter.ask(moment: ReviewPrompt.formKey(.bud), covered: false, overlayShowing: false)
        await prompter.ask(moment: ReviewPrompt.formKey(.bloom), covered: false, overlayShowing: false)
        #expect(store.requested == 6)
        #expect(try await prefs.reviewMomentsAsked().count == 6, "remembered in the preferences store")
    }

    @Test func nothingIsAskedOverAnOverlayDuringOnboardingOrWhileKeptIsCovered() async throws {
        let store = Counting()
        let prompter = ReviewPrompter(prefs: prefs, requester: store)
        await prompter.ask(moment: ReviewPrompt.keptDay, covered: false, overlayShowing: true)

        try await prefs.updateSettings { var s = $0; s.onboardingDone = false; return s }
        await prompter.ask(moment: ReviewPrompt.keptDay, covered: false, overlayShowing: false)
        try await prefs.updateSettings { var s = $0; s.onboardingDone = true; return s }

        // The Locked screen or a break over the tabs, or KEPT not in front.
        await prompter.ask(moment: ReviewPrompt.keptDay, covered: true, overlayShowing: false)

        #expect(store.requested == 0, "never requested")
        #expect(try await prefs.reviewMomentsAsked().isEmpty, "and not used up: the next clear moment still asks")
        await prompter.ask(moment: ReviewPrompt.keptDay, covered: false, overlayShowing: false)
        #expect(store.requested == 1)
    }

    @Test func aFailingFlowIsSwallowedAndCountsAsAsked() async throws {
        let store = Counting(fail: true)
        let prompter = ReviewPrompter(prefs: prefs, requester: store)
        await prompter.ask(moment: ReviewPrompt.keptDay, covered: false, overlayShowing: false)
        #expect(store.requested == 1)
        await prompter.ask(moment: ReviewPrompt.keptDay, covered: false, overlayShowing: false)
        #expect(store.requested == 1, "no retry, no message")
    }

    /// Sprig, the first form, is never a moment (`ReviewPrompt.formKey`), so it never asks.
    @Test func noMomentAsksNothing() async throws {
        let store = Counting()
        await ReviewPrompter(prefs: prefs, requester: store).ask(moment: ReviewPrompt.formKey(.sprig), covered: false, overlayShowing: false)
        #expect(store.requested == 0)
    }

    /// Two carry-ons at once (the celebration and the evolve moment closing together) ask once.
    @Test func twoAsksAtOnceForOneMomentRequestOnce() async throws {
        let store = Counting()
        let prompter = ReviewPrompter(prefs: prefs, requester: store)
        async let first: Void = prompter.ask(moment: ReviewPrompt.keptDay, covered: false, overlayShowing: false)
        async let second: Void = prompter.ask(moment: ReviewPrompt.keptDay, covered: false, overlayShowing: false)
        _ = await (first, second)
        #expect(store.requested == 1)
    }

    /// "Start fresh" wipes the preferences, the asked moments with them, as on Android.
    @Test func theAskedMomentsLiveInThePreferences() async throws {
        #expect(try await prefs.claimReviewMoment(ReviewPrompt.keptDay))
        #expect(try await !prefs.claimReviewMoment(ReviewPrompt.keptDay))
        #expect(try await prefs.reviewMomentsAsked() == [ReviewPrompt.keptDay])
        try await prefs.clearAll()
        #expect(try await prefs.reviewMomentsAsked().isEmpty)
    }
}
