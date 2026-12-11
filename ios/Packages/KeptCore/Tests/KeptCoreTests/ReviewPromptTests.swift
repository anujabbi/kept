import Testing
@testable import KeptCore

/// When KEPT asks the App Store for a review (issue #270), and where the Settings row opens.
struct ReviewPromptTests {
    private let clear = ReviewPrompt.Surfaces()

    @Test func aKeptDayAsksOnceEver() {
        #expect(ReviewPrompt.shouldAsk(moment: ReviewPrompt.keptDay, asked: [], surfaces: clear))
        #expect(!ReviewPrompt.shouldAsk(moment: ReviewPrompt.keptDay, asked: [ReviewPrompt.keptDay], surfaces: clear), "a later kept day")
    }

    @Test func everyFormAfterSprigIsItsOwnMomentAskedOnce() throws {
        let keys = SprigForm.allCases.compactMap { ReviewPrompt.formKey($0) }
        #expect(Set(keys).count == SprigForm.allCases.count - 1, "Bud, Bloom, Thicket, Grove, Ancient, Celestial")
        #expect(ReviewPrompt.formKey(.sprig) == nil, "Sprig is where everyone starts, not a step up")
        let bud = try #require(ReviewPrompt.formKey(.bud))
        #expect(ReviewPrompt.shouldAsk(moment: bud, asked: [ReviewPrompt.keptDay], surfaces: clear))
        #expect(!ReviewPrompt.shouldAsk(moment: bud, asked: [bud], surfaces: clear), "Bud regained after a lost streak")
        #expect(ReviewPrompt.shouldAsk(moment: ReviewPrompt.formKey(.bloom), asked: [bud], surfaces: clear), "Bloom is new even after Bud")
        #expect(!ReviewPrompt.shouldAsk(moment: nil, asked: [], surfaces: clear), "no moment, no ask")
    }

    /// The keys are stored, so they are Android's, letter for letter.
    @Test func theKeysAreTheAndroidKeys() {
        #expect(ReviewPrompt.keptDay == "kept_day")
        #expect(SprigForm.allCases.compactMap { ReviewPrompt.formKey($0) } == ["form_bud", "form_bloom", "form_thicket", "form_grove", "form_ancient", "form_celestial"])
    }

    @Test func neverOverTheLockScreenABreakOnboardingOrAMoment() {
        let m = ReviewPrompt.keptDay
        #expect(!ReviewPrompt.shouldAsk(moment: m, asked: [], surfaces: ReviewPrompt.Surfaces(lockOrBreak: true)), "lock screen or break")
        #expect(!ReviewPrompt.shouldAsk(moment: m, asked: [], surfaces: ReviewPrompt.Surfaces(onboarding: true)), "onboarding")
        #expect(!ReviewPrompt.shouldAsk(moment: m, asked: [], surfaces: ReviewPrompt.Surfaces(overlay: true)), "celebration or evolve overlay")
    }

    /// The iPhone's `the_play_store_app_when_one_handles_market_else_the_web_listing`: one link,
    /// to the listing's write-a-review page, and none without the app's id.
    @Test func theAppStoreListingOpensOnItsReviewPageAndNotAtAllWithoutAnId() {
        #expect(AppStoreListing.reviewUri("6756301234") == "https://apps.apple.com/app/id6756301234?action=write-review")
        #expect(AppStoreListing.reviewUri(" 6756301234 ") == "https://apps.apple.com/app/id6756301234?action=write-review")
        #expect(AppStoreListing.reviewUri(nil) == nil)
        #expect(AppStoreListing.reviewUri("") == nil)
        #expect(AppStoreListing.reviewUri("  ") == nil)
        #expect(AppStoreListing.reviewUri("com.zenai.kept.ios") == nil, "a bundle id is not an Apple ID")
    }
}
