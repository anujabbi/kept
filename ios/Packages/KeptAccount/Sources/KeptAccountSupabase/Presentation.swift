#if os(iOS)
    import UIKit

    /// Where an account sheet is shown from. Android is handed an activity; here the sheet finds
    /// the app's front window by itself.
    @MainActor
    enum Presentation {
        /// The key window of the scene in front, else of any connected scene.
        static func window() -> UIWindow? {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
            return scene?.keyWindow ?? scene?.windows.first
        }

        /// The view controller on top of that window: the last one presented over its root.
        static func viewController() -> UIViewController? {
            var top = window()?.rootViewController
            while let presented = top?.presentedViewController, !presented.isBeingDismissed { top = presented }
            return top
        }
    }
#endif
