import OSLog
import SwiftUI

@main
struct KeptApp: App {
    init() {
        // Which keys reached the build, never their values.
        let config = AppConfig.current
        Logger(subsystem: "com.zenai.kept.ios", category: "config").info(
            "posthog=\(config.postHogProjectToken != nil) supabase=\(config.supabasePublishableKey != nil) google=\(config.googleIOSClientID != nil)"
        )
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
