#if os(iOS)
import FamilyControls
import Foundation
import KeptLockCore
import os

/// Screen Time access: whether KEPT has it, and asking for it. The app's `PermissionsSource`
/// answers `.screenTime` with `granted()` and `request()`.
///
/// KEPT asks as an individual (`requestAuthorization(for: .individual)`): the person locks their
/// own phone, with Face ID or their passcode, and can take the access away again in
/// Settings → Screen Time.
public enum ScreenTimeAuthorization {
    /// What Screen Time answers this instant. Just after the process starts this can be "not
    /// asked yet" for someone who granted access long ago: Screen Time loads its answer in the
    /// background. `granted()` allows for that; this does not.
    public static var isGrantedNow: Bool { isGranted(AuthorizationCenter.shared.authorizationStatus) }

    /// Whether access is granted, for `PermissionsSource.granted(.screenTime)`.
    public static func granted() async -> Bool {
        await settledAccess() == .granted
    }

    /// Shows the system's request, for `PermissionsSource.request(.screenTime)`. True if access
    /// is granted when it returns. The system asks again each time until the person allows it,
    /// so there is no "go to Settings" fallback to open.
    ///
    /// After it returns true, call the enforcer's `refresh()`: the schedules can only be
    /// registered once access exists.
    @MainActor
    public static func request() async -> Bool {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        } catch {
            // The person said no, or cancelled Face ID. The status below says so.
            Logger(subsystem: "com.zenai.kept.ios", category: "lock")
                .info("Screen Time access was not granted: \(String(describing: error), privacy: .public)")
        }
        settled.withLock { $0 = true }
        return isGrantedNow
    }

    /// The access as the lock reads it. `notDetermined` says what "not asked yet" counts as: off
    /// in the app, where it is the truth for someone who skipped the permission; unknown in an
    /// extension, where it is also what a freshly started process reads before the real answer
    /// has loaded, and a day must not be marked unprotected on that.
    public static func access(notDetermined: ScreenTimeAccess) -> ScreenTimeAccess {
        let status = AuthorizationCenter.shared.authorizationStatus
        if isGranted(status) { return .granted }
        return status == .notDetermined ? notDetermined : .off
    }

    /// The access for the app: the first time, "not asked yet" is given up to a second to turn
    /// into the real answer; after that, and after `request()`, it is read as it stands.
    public static func settledAccess() async -> ScreenTimeAccess {
        if !settled.withLock({ $0 }) {
            for _ in 0..<20 where AuthorizationCenter.shared.authorizationStatus == .notDetermined {
                try? await Task.sleep(for: .milliseconds(50))
            }
            settled.withLock { $0 = true }
        }
        return access(notDetermined: .off)
    }

    /// Anything but "not asked yet" and "refused" is access. Written this way round because
    /// Apple has added a second approved status (with data access) and may add more.
    private static func isGranted(_ status: AuthorizationStatus) -> Bool {
        status != .notDetermined && status != .denied
    }

    /// Whether this process has already waited for Screen Time's answer to load.
    private static let settled = OSAllocatedUnfairLock(initialState: false)
}
#endif
