// The iPhone counterpart of core/lock/RequiredPermissions.kt and the `PermissionKind` enum in
// core/lock/Permissions.kt. Android needs usage access, an overlay, notifications and a battery
// exemption; an iPhone needs Screen Time access, and offers notifications and the camera.

/// The raw value is the `permission` property on `permission_granted` / `permission_denied`.
public enum PermissionKind: String, CaseIterable, Sendable {
    case screenTime = "screen_time"
    case notifications
    case camera

    public var eventValue: String { rawValue }
}

/// Which permissions gate what, and the copy that names them. Pure so the matrix is unit tested;
/// the app answers the "is it granted" half on a device.
///
/// One gate on iPhone. The lock cannot run without Screen Time access, so that is what onboarding
/// waits for and what Home's "Lock is off" card watches. Notifications are recommended, not
/// required: iOS enforces the shield itself, so nothing about the lock depends on them.
public enum RequiredPermissions {
    /// What the onboarding Continue button waits for, in the order the cards show them.
    public static let onboardingGate: [PermissionKind] = [.screenTime]

    /// What the lock cannot enforce without. Drives Home's "Lock is off" card and protection gaps.
    public static let lockGate: [PermissionKind] = [.screenTime]

    /// The cards on the permissions page, top to bottom.
    public static let cards: [PermissionKind] = [.screenTime, .notifications, .camera]

    public static func missing(kinds: [PermissionKind], granted: (PermissionKind) -> Bool) -> [PermissionKind] {
        kinds.filter { !granted($0) }
    }

    /// The name as it reads mid-sentence; `IPhoneCopy.permissionTitle` is the card title.
    public static func name(_ kind: PermissionKind) -> String {
        switch kind {
        case .screenTime: "Screen Time access"
        case .notifications: "notifications"
        case .camera: "camera"
        }
    }

    /// "a", "a and b", "a, b and c".
    public static func names(_ kinds: [PermissionKind]) -> String {
        switch kinds.count {
        case 0: return ""
        case 1: return name(kinds[0])
        default: return kinds.dropLast().map(name).joined(separator: ", ") + " and " + name(kinds[kinds.count - 1])
        }
    }

    public static func continueLabel(_ missing: [PermissionKind]) -> String {
        missing.isEmpty ? "Continue" : "Continue without the lock"
    }

    /// The line under the onboarding button, or nil when nothing is missing.
    public static func onboardingWarning(_ missing: [PermissionKind]) -> String? {
        if missing.isEmpty { return nil }
        if missing.contains(where: lockGate.contains) {
            return "Without \(names(missing)) nothing locks and days won't count. You can grant \(missing.count == 1 ? "it" : "them") later in Settings."
        }
        return "Without notifications there are no reminders and no daily recap. You can grant it later in Settings."
    }

    /// The tag beside a permission card's name: "On" once granted, else "Required" for the
    /// onboarding gate, "For photo habits" for the camera, "Recommended" for the rest.
    public static func tag(kind: PermissionKind, granted: Bool) -> String {
        if granted { return "On" }
        if onboardingGate.contains(kind) { return "Required" }
        if kind == .camera { return "For photo habits" }
        return "Recommended"
    }

    /// Body of Home's "Lock is off" card; `missing` is non-empty and drawn from `lockGate`.
    public static func lockOffBody(_ missing: [PermissionKind]) -> String {
        let plural = missing.count > 1
        let list = names(missing)
        let capitalised = list.prefix(1).uppercased() + list.dropFirst()
        return "\(capitalised) \(plural ? "are" : "is") off. Today won't count until \(plural ? "they're" : "it's") back on."
    }
}
