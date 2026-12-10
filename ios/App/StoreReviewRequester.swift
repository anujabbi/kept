import KeptData
import StoreKit
import UIKit

/// Apple's review prompt (#270), where Android has Play's in-app review. StoreKit decides whether
/// the sheet shows at all (a few times a year at most, and never for someone who turned the
/// requests off in Settings) and tells the app nothing either way, so KEPT only ever asks.
struct StoreReviewRequester: ReviewRequesting {
    func requestReview() async {
        await MainActor.run {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) else { return }
            AppStore.requestReview(in: scene)
        }
    }
}
