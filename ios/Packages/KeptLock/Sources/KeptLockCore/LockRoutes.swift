import KeptCore

/// Where the "Tap to open KEPT" notification leads.
///
/// These two strings MUST match the route constants of the notifications package (KeptNotify),
/// which reads a tapped notification's `userInfo` and opens the place it names. KeptNotify was
/// being written at the same time as this file; once both are merged, define them in one of the
/// two places and delete the other.
public enum LockRoutes {
    /// The `userInfo` key whose value is the place in KEPT a tap opens. Android's is the intent
    /// extra `route` (`KeptNotifications.EXTRA_ROUTE`).
    public static let userInfoKey = "route"

    /// The in-app Locked screen, as the URL the app's `kept` scheme opens.
    public static let locked = "kept://locked"
}

/// The notification the shield's "Open KEPT" button posts. A shield cannot open an app itself, so
/// the button leaves a notification to tap (docs/ios/IOS-PLAN.md, "Lock on iPhone", 4).
public enum OpenKeptNotice {
    /// One identifier, so pressing the button again replaces the notification instead of
    /// stacking another.
    public static let identifier = "kept.open-kept"

    public static let title = IPhoneCopy.openKeptNotificationTitle
    public static let body = IPhoneCopy.openKeptNotificationBody

    /// `userInfo` values are strings only, so the dictionary can cross into any process.
    public static let userInfo: [String: String] = [LockRoutes.userInfoKey: LockRoutes.locked]
}
