import KeptFeatures
import KeptUI
import SwiftUI

/// The SwiftUI root: the theme, edge-to-edge insets, the status bar, and the app itself.
struct AppRoot: View {
    let services: AppServices
    let phase: ScenePhaseModel

    var body: some View {
        KeptTheme {
            KeptApp(
                deps: services.deps, navigator: services.navigator,
                seed: services.launchSeed, lockFrom: services.launchLockFrom, due: services.launchDue
            )
        }
        .enableDaybreakEdgeToEdge()
        .environment(\.scenePhase, phase.value)
        .onPreferenceChange(StatusBarIconsKey.self) { value in
            let light = StatusBarIconsKey.lightIcons(value)
            Task { @MainActor in StatusBarBridge.set(light) }
        }
    }
}

/// Carries the screens' status-bar request to the hosting controller, which is the only thing
/// UIKit asks.
@MainActor
enum StatusBarBridge {
    static func set(_ light: Bool) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for window in scenes.flatMap(\.windows) {
            (window.rootViewController as? StatusBarHostingController<AppRoot>)?.lightIcons = light
        }
    }
}
