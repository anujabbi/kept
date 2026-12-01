// The object iOS hands notification events to. No Kotlin file behind this one: on Android a tap
// arrives as MainActivity's intent, a "Mark done" button as a broadcast to
// NotificationActionReceiver, and nobody is asked how to show a notification over the app.

import Foundation
import KeptData
import UserNotifications

/// The app's `UNUserNotificationCenterDelegate`. It decides how a notification that arrives with
/// KEPT in front is shown (`KeptNotifications.presentation`), and passes what the person does
/// with a notification to `NotificationActionReceiver`, handing the app the screen to open.
///
/// Build one at launch, keep it for the life of the process (the system's reference is weak) and
/// call `install()` before the app has finished launching: a tap or a button that starts the app
/// is delivered as soon as launch ends, and is lost if no delegate is set by then.
public final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    private let receiver: NotificationActionReceiver
    private let notifications: KeptNotifications
    private let reminders: (any ReminderScheduling)?
    private let onRoute: @MainActor @Sendable (NotificationRoute) -> Void

    /// - Parameters:
    ///   - reminders: told when a reminder arrives with KEPT in front, so `reminder_fired` is
    ///     reported then and not at the next change.
    ///   - onRoute: the screen a tap or "Open KEPT" asks for. On a cold start it can come before
    ///     the first screen exists, so the app keeps it until its navigation is ready.
    public init(
        receiver: NotificationActionReceiver,
        notifications: KeptNotifications,
        reminders: (any ReminderScheduling)? = nil,
        onRoute: @escaping @MainActor @Sendable (NotificationRoute) -> Void
    ) {
        self.receiver = receiver
        self.notifications = notifications
        self.reminders = reminders
        self.onRoute = onRoute
    }

    /// Makes this the delegate of the app's notification centre.
    public func install() {
        UNUserNotificationCenter.current().delegate = self
    }

    // The completion-handler forms, not the `async` ones: an `async` form that is not on the main
    // actor calls the system's completion handler from a background thread, and UIKit expects it
    // on the main thread; one that is on the main actor cannot take these parameters, which are
    // not `Sendable`. Here the system's objects are read where they are handed over and only
    // plain values go on.

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let request = SystemNotificationCenter.request(notification.request)
        let shown = KeptNotifications.presentation(request)
        if KeptNotifications.isReminder(request.identifier), shown.contains(.banner) {
            // A rung has just fired over the app: it takes the place of the one before it, as on
            // Android, and is reported.
            Task { [notifications, reminders] in
                await notifications.clearReminder(except: request.identifier)
                await reminders?.rescheduleAll()
            }
        }
        completionHandler(Self.options(shown))
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let received = Self.response(response)
        let done = Completion(call: completionHandler)
        // The system keeps a background launch alive until the handler is called, so it is called
        // only when the tick is stored, the shields are lifted and the reminders are in line.
        Task { @MainActor [receiver, onRoute] in
            if let route = await receiver.onReceive(received) { onRoute(route) }
            done.call()
        }
    }

    /// The system's completion handler on its way to the main actor. `@unchecked Sendable` because
    /// the block is not declared `Sendable` and there is no other way to call it after the work,
    /// which is asynchronous. It is safe: the block is handed over for exactly this, nothing else
    /// holds it, and it is called once, on the main actor.
    private struct Completion: @unchecked Sendable {
        let call: () -> Void
    }

    static func options(_ shown: NotificationPresentation) -> UNNotificationPresentationOptions {
        var options: UNNotificationPresentationOptions = []
        if shown.contains(.banner) { options.insert(.banner) }
        if shown.contains(.list) { options.insert(.list) }
        if shown.contains(.sound) { options.insert(.sound) }
        return options
    }

    static func response(_ response: UNNotificationResponse) -> NotificationResponse {
        NotificationResponse(
            action: action(response.actionIdentifier),
            request: SystemNotificationCenter.request(response.notification.request)
        )
    }

    static func action(_ identifier: String) -> NotificationResponse.Action {
        switch identifier {
        case UNNotificationDefaultActionIdentifier: .open
        case UNNotificationDismissActionIdentifier: .dismiss
        default: .button(identifier)
        }
    }
}
