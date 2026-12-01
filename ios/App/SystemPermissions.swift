import AVFoundation
import KeptAnalytics
import KeptCore
import KeptData
import KeptLock
import KeptNotify
import UIKit

/// Whether each permission is granted on this phone, and the system's way of asking.
struct SystemPermissions: PermissionsSource {
    let notifications: KeptNotifications
    let analytics: any Analytics
    /// Called after a permission was just granted: the lock or the reminders can now be set up.
    let onGranted: @Sendable (PermissionKind) async -> Void

    func granted(_ kind: PermissionKind) async -> Bool {
        #if DEBUG
        // The Simulator has no Screen Time. This launch argument lets a debug build be walked as
        // if access were granted; it changes nothing about the shields, which still cannot run.
        if kind == .screenTime, ProcessInfo.processInfo.arguments.contains("-screenTimeGranted") { return true }
        #endif
        switch kind {
        case .screenTime: return await ScreenTimeAuthorization.granted()
        case .notifications: return await notifications.canPost()
        case .camera: return AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        }
    }

    func request(_ kind: PermissionKind) async -> Bool {
        let now: Bool
        switch kind {
        case .screenTime:
            now = await ScreenTimeAuthorization.request()
        case .notifications:
            if await notifications.authorization() == .notDetermined {
                now = await notifications.requestPermission()
            } else {
                await openSettings()
                now = await notifications.canPost()
            }
        case .camera:
            if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                now = await AVCaptureDevice.requestAccess(for: .video)
            } else {
                await openSettings()
                now = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
            }
        }
        analytics.capture(
            event: now ? AnalyticsEvents.permissionGranted : AnalyticsEvents.permissionDenied,
            properties: [AnalyticsProperties.permission: kind.eventValue]
        )
        if now { await onGranted(kind) }
        return now
    }

    /// The system asks once. After a refusal the only way is KEPT's page in the Settings app.
    @MainActor private func openSettings() async {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        await UIApplication.shared.open(url)
    }
}
