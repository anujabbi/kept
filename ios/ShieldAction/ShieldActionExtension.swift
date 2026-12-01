import KeptLockCore
import ManagedSettings
import OSLog
import UserNotifications

/// Handles the shield's two buttons (docs/ios/IOS-PLAN.md, "Lock on iPhone", 4).
///
/// - "Open KEPT": a shield cannot open an app, so this posts a notification, "Tap to open KEPT",
///   whose tap takes the person to the Locked screen in KEPT (`LockRoutes.locked`); notes the
///   press for the `lock_shown` count; and leaves the shield where it is (`.defer`).
/// - "Not now": closes the locked app.
final class ShieldActionExtension: ShieldActionDelegate {
    override func handle(action: ShieldAction, for application: ApplicationToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(respond(to: action))
    }

    override func handle(action: ShieldAction, for webDomain: WebDomainToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(respond(to: action))
    }

    override func handle(action: ShieldAction, for category: ActivityCategoryToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(respond(to: action))
    }

    private func respond(to action: ShieldAction) -> ShieldActionResponse {
        guard action == .primaryButtonPressed else { return .close }
        ShieldSurface.shared?.bumpLockShown()
        // The notification is handed to the system before the answer goes back: once it has,
        // this process may be stopped. The wait is short and on the system's own thread.
        Blocking.run(timeout: 3) { await Self.postOpenKept() }
        return .defer
    }

    /// Delivered at once. It only shows if the person allowed KEPT's notifications; without them
    /// the button can do no more than keep the shield up.
    private static func postOpenKept() async {
        let content = UNMutableNotificationContent()
        content.title = OpenKeptNotice.title
        content.body = OpenKeptNotice.body
        content.userInfo = OpenKeptNotice.userInfo
        let request = UNNotificationRequest(identifier: OpenKeptNotice.identifier, content: content, trigger: nil)
        do {
            try await UNUserNotificationCenter.current().add(request)
        } catch {
            Logger(subsystem: "com.zenai.kept.ios", category: "lock")
                .error("the Open KEPT notification was not posted: \(String(describing: error), privacy: .public)")
        }
    }
}
