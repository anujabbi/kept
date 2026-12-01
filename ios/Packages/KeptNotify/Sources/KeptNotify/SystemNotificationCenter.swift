// The real notification centre. No Kotlin file behind this one: it is the iPhone's counterpart of
// the NotificationManager and AlarmManager calls in core/notify and core/work.

import Foundation
import KeptCore
import UserNotifications

/// `NotificationCenterPort` over `UNUserNotificationCenter`. Holds nothing: the system's centre is
/// asked for on every call, so the value is free to build and to pass between tasks.
public struct SystemNotificationCenter: NotificationCenterPort {
    public init() {}

    private var center: UNUserNotificationCenter { .current() }

    public func authorizationStatus() async -> NotificationAuthorization {
        Self.authorization(await center.notificationSettings().authorizationStatus)
    }

    public func requestAuthorization() async -> Bool {
        // A refusal by the system reads as "not allowed", the same as the person saying no.
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    public func add(_ request: NotificationRequest) async throws {
        try await center.add(Self.systemRequest(request))
    }

    public func pendingRequests() async -> [NotificationRequest] {
        await center.pendingNotificationRequests().map(Self.request)
    }

    public func removePending(_ identifiers: [String]) async {
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    public func deliveredNotifications() async -> [DeliveredNotification] {
        await center.deliveredNotifications().map(Self.delivered)
    }

    public func removeDelivered(_ identifiers: [String]) async {
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    public func categories() async -> Set<NotificationCategory> {
        Set(await center.notificationCategories().map(Self.category))
    }

    public func setCategories(_ categories: Set<NotificationCategory>) async {
        center.setNotificationCategories(Set(categories.map(Self.systemCategory)))
    }

    // MARK: - To the system's types

    static func systemRequest(_ request: NotificationRequest) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = request.title
        content.body = request.body
        content.userInfo = request.userInfo
        content.categoryIdentifier = request.categoryIdentifier
        content.threadIdentifier = request.threadIdentifier
        content.sound = request.sound ? .default : nil
        content.interruptionLevel = request.interruption == .passive ? .passive : .active
        return UNNotificationRequest(identifier: request.identifier, content: content, trigger: request.fireAt.map(trigger))
    }

    /// A date and time on the wall clock, once. The Gregorian calendar is named, since the year is
    /// a Gregorian one whatever calendar the phone shows; no zone is named, so the time is read in
    /// the zone the phone is in when it comes.
    static func trigger(_ at: LocalDateTime) -> UNCalendarNotificationTrigger {
        var components = DateComponents()
        components.calendar = Calendar(identifier: .gregorian)
        components.year = at.date.year
        components.month = at.date.month
        components.day = at.date.day
        components.hour = at.time.hour
        components.minute = at.time.minute
        components.second = at.time.second
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
    }

    static func systemCategory(_ category: NotificationCategory) -> UNNotificationCategory {
        UNNotificationCategory(
            identifier: category.identifier,
            actions: category.actions.map { action in
                UNNotificationAction(identifier: action.identifier, title: action.title, options: action.foreground ? [.foreground] : [])
            },
            intentIdentifiers: [],
            options: []
        )
    }

    // MARK: - From the system's types

    static func authorization(_ status: UNAuthorizationStatus) -> NotificationAuthorization {
        switch status {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        case .authorized: return .authorized
        case .provisional: return .provisional
        #if os(iOS)
        case .ephemeral: return .ephemeral
        #endif
        @unknown default: return .denied
        }
    }

    static func request(_ request: UNNotificationRequest) -> NotificationRequest {
        let content = request.content
        var userInfo: [String: String] = [:]
        for (key, value) in content.userInfo {
            if let key = key as? String, let value = value as? String { userInfo[key] = value }
        }
        return NotificationRequest(
            identifier: request.identifier,
            title: content.title,
            body: content.body,
            userInfo: userInfo,
            categoryIdentifier: content.categoryIdentifier,
            threadIdentifier: content.threadIdentifier,
            sound: content.sound != nil,
            interruption: content.interruptionLevel == .passive ? .passive : .active,
            fireAt: (request.trigger as? UNCalendarNotificationTrigger).flatMap { fireAt($0.dateComponents) }
        )
    }

    static func fireAt(_ components: DateComponents) -> LocalDateTime? {
        guard let year = components.year, let month = components.month, let day = components.day,
              let hour = components.hour, let minute = components.minute
        else { return nil }
        return LocalDateTime.of(year, month, day, hour, minute, components.second ?? 0)
    }

    static func delivered(_ notification: UNNotification) -> DeliveredNotification {
        DeliveredNotification(request: request(notification.request), date: Instant(notification.date))
    }

    static func category(_ category: UNNotificationCategory) -> NotificationCategory {
        NotificationCategory(
            identifier: category.identifier,
            actions: category.actions.map { action in
                NotificationAction(identifier: action.identifier, title: action.title, foreground: action.options.contains(.foreground))
            }
        )
    }
}
