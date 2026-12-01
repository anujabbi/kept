// Where a tap on a notification lands. On Android this is the "route" string extra that
// KeptNotifications.kt puts on the intent and MainActivity.kt reads back ("home", "recap",
// "settings"); the iPhone adds "locked" for the way in from Apple's shield.

import Foundation

/// The screen a notification opens. The raw value is what travels in the notification's
/// `userInfo` under `NotificationRoute.userInfoKey`, and the host of the `kept://` link.
public enum NotificationRoute: String, CaseIterable, Sendable {
    case home
    /// The end-of-day recap.
    case recap
    case settings
    /// The in-app Locked screen: where "Open KEPT" on the shield leads.
    case locked

    /// The `userInfo` key every KEPT notification carries its route under.
    public static let userInfoKey = "route"

    /// The scheme of KEPT's own links: `kept://locked`.
    public static let urlScheme = "kept"

    /// The route's `userInfo` value.
    public var value: String { rawValue }

    /// The route named by a notification's `userInfo`, or nil when it names none KEPT knows.
    public static func parse(_ userInfo: [AnyHashable: Any]) -> NotificationRoute? {
        (userInfo[userInfoKey] as? String).flatMap(NotificationRoute.init(rawValue:))
    }

    /// `kept://locked`, for a place that can only hand over a link.
    public var url: URL? { URL(string: "\(Self.urlScheme)://\(rawValue)") }

    /// The route a `kept://` link names, or nil for any other link.
    public static func parse(url: URL) -> NotificationRoute? {
        guard url.scheme?.lowercased() == urlScheme else { return nil }
        return url.host().flatMap(NotificationRoute.init(rawValue:))
    }
}
