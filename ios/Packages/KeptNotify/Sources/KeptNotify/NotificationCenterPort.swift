// The seam in front of UNUserNotificationCenter. No Kotlin file behind this one: Android's
// NotificationManager is faked by Robolectric in its tests; here the notification layer talks to
// this protocol, so every decision runs on a Mac against `RecordingNotificationCenter`.

import Foundation
import KeptCore

/// Whether the person lets KEPT notify.
public enum NotificationAuthorization: CaseIterable, Sendable {
    /// Not asked yet.
    case notDetermined
    case denied
    case authorized
    /// Delivered quietly to Notification Centre until the person decides.
    case provisional
    /// An App Clip's temporary permission.
    case ephemeral

    /// True when a notification handed over now will be shown.
    public var allowsPosting: Bool {
        switch self {
        case .authorized, .provisional, .ephemeral: true
        case .notDetermined, .denied: false
        }
    }
}

/// How loudly a notification arrives.
public enum NotificationInterruption: Sendable {
    /// Lights the screen and shows a banner.
    case active
    /// Goes straight to Notification Centre: no banner, no sound, the screen stays dark.
    case passive
}

/// One notification, as a plain value. `fireAt` nil shows it now; otherwise it waits for that
/// wall-clock time in whatever zone the phone is in when it comes, as the lock window does.
public struct NotificationRequest: Equatable, Sendable {
    /// A notification with the identifier of one already waiting or showing replaces it.
    public var identifier: String
    public var title: String
    public var body: String
    public var userInfo: [String: String]
    /// The `NotificationCategory` that gives it its buttons, or "" for none.
    public var categoryIdentifier: String
    /// Notifications that share one are stacked together in Notification Centre.
    public var threadIdentifier: String
    /// The default sound, or none.
    public var sound: Bool
    public var interruption: NotificationInterruption
    public var fireAt: LocalDateTime?

    public init(
        identifier: String,
        title: String,
        body: String,
        userInfo: [String: String] = [:],
        categoryIdentifier: String = "",
        threadIdentifier: String = "",
        sound: Bool = true,
        interruption: NotificationInterruption = .active,
        fireAt: LocalDateTime? = nil
    ) {
        self.identifier = identifier
        self.title = title
        self.body = body
        self.userInfo = userInfo
        self.categoryIdentifier = categoryIdentifier
        self.threadIdentifier = threadIdentifier
        self.sound = sound
        self.interruption = interruption
        self.fireAt = fireAt
    }
}

/// A button on a notification.
public struct NotificationAction: Hashable, Sendable {
    public var identifier: String
    public var title: String
    /// True opens KEPT; false is handled in the background with nothing of KEPT shown.
    public var foreground: Bool

    public init(identifier: String, title: String, foreground: Bool = false) {
        self.identifier = identifier
        self.title = title
        self.foreground = foreground
    }
}

/// The buttons of every notification that names this category. iOS keeps buttons apart from the
/// notification, so a set of buttons has to be registered before a notification can carry it.
public struct NotificationCategory: Hashable, Sendable {
    public var identifier: String
    public var actions: [NotificationAction]

    public init(identifier: String, actions: [NotificationAction]) {
        self.identifier = identifier
        self.actions = actions
    }
}

/// A notification in Notification Centre, and when it arrived.
public struct DeliveredNotification: Equatable, Sendable {
    public var request: NotificationRequest
    public var date: Instant

    public init(request: NotificationRequest, date: Instant) {
        self.request = request
        self.date = date
    }
}

/// What the notification layer needs of the system's notification centre.
public protocol NotificationCenterPort: Sendable {
    func authorizationStatus() async -> NotificationAuthorization
    /// Shows the system's question if it has not been asked. True when notifications are allowed
    /// afterwards.
    func requestAuthorization() async -> Bool

    /// Shows `request` now, or holds it until `request.fireAt`.
    func add(_ request: NotificationRequest) async throws
    /// Those still waiting for their time.
    func pendingRequests() async -> [NotificationRequest]
    func removePending(_ identifiers: [String]) async

    /// Those in Notification Centre.
    func deliveredNotifications() async -> [DeliveredNotification]
    func removeDelivered(_ identifiers: [String]) async

    func categories() async -> Set<NotificationCategory>
    /// Replaces the whole registered set.
    func setCategories(_ categories: Set<NotificationCategory>) async
}
