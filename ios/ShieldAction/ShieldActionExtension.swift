import KeptLockCore
import KeptNotify
import ManagedSettings

/// Handles the shield's two buttons (docs/ios/IOS-PLAN.md, "Lock on iPhone", 4).
///
/// - "Open KEPT": a shield cannot open an app, so this posts a notification, "Tap to open KEPT",
///   whose tap takes the person to the Locked screen in KEPT (`NotificationRoute.locked`); notes the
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
        // It only shows if the person allowed KEPT's notifications; without them the button can do
        // no more than keep the shield up.
        Blocking.run(timeout: 3) { await KeptNotifications().openKept() }
        return .defer
    }
}
