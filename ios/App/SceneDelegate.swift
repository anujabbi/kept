import KeptFeatures
import KeptNotify
import SwiftUI
import UIKit

/// The one window, and what Android does in `MainActivity`: come to the front, go to the back,
/// be opened by a link.
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    /// The scene's phase for SwiftUI. Only SwiftUI's own `App` lifecycle sets
    /// `EnvironmentValues.scenePhase`; under this delegate it would read `.background` for ever,
    /// which stops Sprig's frame clock and every "on return to the front" refresh.
    private let phase = ScenePhaseModel()

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let services = AppServices.shared
        let window = UIWindow(windowScene: windowScene)
        phase.set(windowScene.activationState)
        window.rootViewController = StatusBarHostingController(rootView: AppRoot(services: services, phase: phase))
        window.makeKeyAndVisible()
        self.window = window
        open(connectionOptions.urlContexts, services)
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        phase.value = .inactive
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        AppServices.shared.cameToFront()
        phase.value = .active
    }

    func sceneWillResignActive(_ scene: UIScene) {
        phase.value = .inactive
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        phase.value = .background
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

/// The scene's phase as SwiftUI's `ScenePhase`, set by `SceneDelegate` and put into the
/// environment by `AppRoot`.
@MainActor @Observable
final class ScenePhaseModel {
    var value: ScenePhase = .inactive

    func set(_ state: UIScene.ActivationState) {
        value = switch state {
        case .foregroundActive: .active
        case .foregroundInactive: .inactive
        default: .background
        }
    }
}
