import Foundation

/// The App Group the app and its three lock extensions share. Everything an extension has to read
/// with the app closed (habits, settings, exceptions) lives in this container.
///
/// The id is also written in `ios/Entitlements/*.entitlements`; `AppGroupTests` keeps them in step.
public enum AppGroup {
    public static let id = "group.com.zenai.kept"

    /// The shared container, or nil when the build is not provisioned for the group.
    public static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
    }

    /// The shared defaults, or nil when the build is not provisioned for the group.
    public static var defaults: UserDefaults? { UserDefaults(suiteName: id) }
}
