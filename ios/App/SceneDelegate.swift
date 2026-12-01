import KeptFeatures
import KeptNotify
import SwiftUI
import UIKit

/// The one window, and what Android does in `MainActivity`: come to the front, go to the back,
/// be opened by a link.
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let services = AppServices.shared
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = StatusBarHostingController(rootView: AppRoot(services: services))
        window.makeKeyAndVisible()
        self.window = window
        open(connectionOptions.urlContexts, services)
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        AppServices.shared.cameToFront()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        AppServices.shared.wentToBack()
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        open(URLContexts, AppServices.shared)
    }

    private func open(_ contexts: Set<UIOpenURLContext>, _ services: AppServices) {
        for context in contexts { services.open(context.url) }
    }
}

/// Hosts the SwiftUI root and gives it what a plain window cannot: status-bar icons that follow
/// the sky (light on a dark sky), without switching the whole app to a dark colour scheme.
final class StatusBarHostingController<Content: View>: UIHostingController<Content> {
    var lightIcons = false {
        didSet { if lightIcons != oldValue { setNeedsStatusBarAppearanceUpdate() } }
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { lightIcons ? .lightContent : .darkContent }
}
