// Port of core/review/ReviewPrompter.kt.

import KeptCore

/// Asks the App Store for its in-app review sheet at a moment (issue #270), if `ReviewPrompt`
/// says so. The moment is remembered as asked before the request goes out, so it never asks twice
/// even if the request fails. The result is never looked at: Apple quotas the sheet and reports
/// the same whether the person rated, dismissed or saw nothing, and a failure is swallowed.
public struct ReviewPrompter: Sendable {
    private let prefs: KeptPreferences
    private let requester: any ReviewRequesting

    public init(prefs: KeptPreferences, requester: any ReviewRequesting) {
        self.prefs = prefs
        self.requester = requester
    }

    /// `covered`: KEPT's own pages are not what the person is looking at. On Android that is the
    /// lock screen or a break in front of KEPT's activity; here it is the Locked screen (and the
    /// break on it) raised over the tabs, or KEPT not being the app in front. `overlayShowing`:
    /// the celebration or the evolve moment is still up.
    public func ask(moment: String?, covered: Bool, overlayShowing: Bool) async {
        do {
            let surfaces = ReviewPrompt.Surfaces(
                lockOrBreak: covered,
                onboarding: try await !prefs.currentSettings().onboardingDone,
                overlay: overlayShowing
            )
            guard ReviewPrompt.shouldAsk(moment: moment, asked: try await prefs.reviewMomentsAsked(), surfaces: surfaces) else { return }
            guard let moment, try await prefs.claimReviewMoment(moment) else { return }
            try await requester.requestReview()
        } catch {
            // The store unreadable, no window to ask from, or over quota: carry on exactly as if
            // it had worked.
        }
    }
}
