// Wording that exists only on iPhone. The Android copy is final and is ported word for word in the
// other files; every line here is new, written because the Android line describes something an
// iPhone does differently. It is all in one place so it can be read and approved in one sitting.

public enum IPhoneCopy {
    // MARK: Permissions ("Let KEPT do its job")

    /// Replaces "The lock needs to see which app is in front and step in front of it. …".
    public static let permissionsLine = "The lock uses Apple's Screen Time to keep your apps closed. It never reads what is inside your apps."

    /// Replaces "If usage access goes off during a lock window, …".
    public static let permissionsHollow = "If Screen Time access goes off during a lock window, that day shows as hollow: it does not count, and it does not break your streak."

    public static func permissionTitle(_ kind: PermissionKind) -> String {
        switch kind {
        case .screenTime: "Screen Time"
        case .notifications: "Notifications"
        case .camera: "Camera"
        }
    }

    public static func permissionWhy(_ kind: PermissionKind) -> String {
        switch kind {
        case .screenTime: "Lets KEPT lock your apps until your habits are done. It never sees which apps you have."
        // Android: "Keeps the lock alive with a quiet notification, and brings your daily recap."
        case .notifications: "Brings your reminders and your daily recap."
        // Unchanged from Android.
        case .camera: "Only used when a habit needs a photo."
        }
    }

    /// The reason a protection gap is recorded with, and the "The lock stopped" notification's lead.
    public static let screenTimeOffReason = "Screen Time access was off"

    // MARK: Exceptions ("What stays open?")

    /// Replaces "Phone, messages, maps and camera always work. Add only apps you truly need: …".
    /// An iPhone cannot keep an app open by name; only what the person picks stays open.
    public static let exceptionsLine = "Phone calls always work. Add only apps you truly need, such as Messages or Maps: every exception is a gap in the lock."

    /// Replaces the "Always open" chips.
    public static let alwaysOpenNote = "Phone and emergency calls are never locked."

    /// The lock-change confirm before Apple's picker opens during a lock. Android asks per app
    /// ("Adding Spotify as an exception opens it early"); an iPhone cannot name the app.
    public static let exceptionsWhileLocked = "Your apps are locked right now. Adding an app as an exception opens it early. Still add one?"

    /// Above Apple's app picker, whose own title ("Choose Activities") cannot be changed.
    public static let exceptionsPickerHeader = "Pick the apps that stay open while KEPT locks the rest."
    public static let chooseApps = "Choose apps"
    public static let changeApps = "Change apps"
    public static let noExceptions = "Everything locks"

    // MARK: Night lockdown

    /// Replaces the end of the shutdown sentence, ", apps stay locked. Phone, messages and maps still work."
    public static let nightSentenceEnd = ", apps stay locked. Phone calls still work."

    // MARK: The shield (Apple's screen over a locked app) and the way back into KEPT

    public static let shieldOpenKept = "Open KEPT"
    public static let shieldNotNow = "Not now"
    /// The notification "Open KEPT" posts, because a shield cannot open an app itself.
    public static let openKeptNotificationTitle = "Tap to open KEPT"
    public static let openKeptNotificationBody = "Tick off today's habits to unlock your apps."

    // MARK: The in-app Locked screen

    /// The shield names the app; inside KEPT there is no one app to name.
    public static let lockedHeadline = "Your apps can wait."
    public static let nightHeadline = "It's shutdown time."
    /// Replaces "{App} is open." on the open face: iPhone cannot say which app you were heading to.
    public static let openHeadline = "Apps are open."
    /// Replaces "Open {App}".
    public static let openDone = "Done"

    // MARK: Home

    /// The banner Home shows while a lock holds; it opens the Locked screen.
    public static let lockedBannerTitle = "Apps are locked"
    public static let lockedBannerAction = "Open"

    // MARK: Account

    public static let signInWithApple = "Sign in with Apple"

    // MARK: The restore question ("Welcome back.")

    /// Replaces "KEPT was on this phone before, and Android brought back what you had.". On an
    /// iPhone the data comes back with an iCloud or computer backup, or a transfer from the old
    /// iPhone, so it may be a new phone and no one system to name.
    public static let restoreBody = "KEPT was on your iPhone before, and iOS brought back what you had."
}
