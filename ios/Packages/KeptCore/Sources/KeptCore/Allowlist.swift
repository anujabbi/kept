// Port of core/domain/Allowlist.kt.

/// The hard allowlist is assembled from role holders resolved on the device (dialer, SMS, home,
/// camera, maps, IME, etc.) plus these static packages. It is enforced in code and never editable.
public enum Allowlist {
    /// KEPT can never lock itself. Android reads this from the build's application id (issue #5);
    /// the pure rules have no build to ask, so the Android app's id is written out here.
    public static let ownPackage = "com.zenai.kept"

    public static let `static`: Set<String> = [
        ownPackage,
        "com.android.settings",
        "com.android.systemui",
        "com.android.emergency",
        "com.android.phone",
        "com.android.server.telecom",
        "com.android.dialer",
        "com.google.android.dialer",
        "com.android.mms",
        "com.android.messaging",
        "com.google.android.apps.messaging",
        "com.google.android.permissioncontroller",
        "com.android.permissioncontroller",
        "com.android.packageinstaller",
        "com.google.android.packageinstaller",
        "com.android.providers.downloads.ui",
        "com.google.android.inputmethod.latin",
        "com.android.inputmethod.latin",
        "com.google.android.apps.maps",
        "com.google.android.deskclock",
        "com.android.deskclock",
        "com.google.android.contacts",
        "com.android.contacts",
        "com.google.android.apps.wellbeing",
        "com.android.cellbroadcastreceiver",
        "com.google.android.cellbroadcastreceiver",
        "android",
    ]

    /// Combine static packages with role holders. Anything resolved at runtime (default dialer,
    /// default SMS, default home, default camera, default maps handler, current IME, emergency role)
    /// comes in through `resolved`.
    public static func build(_ resolved: some Collection<String>) -> Set<String> {
        `static`.union(resolved.filter { !KotlinText.isBlank($0) })
    }

    /// Filters a candidate list of installed apps to those the user is allowed to add as exceptions.
    public static func pickable<T>(items: [T], packageOf: (T) -> String, hard: Set<String>) -> [T] {
        items.filter { !hard.contains(packageOf($0)) }
    }
}
