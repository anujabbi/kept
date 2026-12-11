import KeptCore

// Seams the lock, the notifications and the app implement. The data layer and the screens only
// know these protocols, so they build and test on a Mac with no Screen Time and no notifications.

/// Keeps Apple's shields and the Screen Time schedules in line with the stored state.
///
/// On Android a service polls once a second and so notices every change. On iPhone nothing polls:
/// `refresh()` has to be called after anything that can change whether a lock holds (a tick, an
/// undo, a break, a settings or exceptions change, a new day, the app coming to the front). It is
/// safe to call often.
public protocol LockEnforcing: Sendable {
    func refresh() async
}

/// Keeps the pending reminder notifications in line with the stored state. Their wording is fixed
/// when they are scheduled, so `rescheduleAll()` is called after the same changes as the lock.
public protocol ReminderScheduling: Sendable {
    func rescheduleAll() async
    /// Removes pending and delivered reminders, for the Reminders switch going off.
    func clear() async
}

/// Whether each permission is granted, and a way to ask.
public protocol PermissionsSource: Sendable {
    func granted(_ kind: PermissionKind) async -> Bool
    /// Asks the system, or opens Settings when the system will not ask again. True if it is granted
    /// when this returns.
    func request(_ kind: PermissionKind) async -> Bool
}

extension PermissionsSource {
    public func missing(_ kinds: [PermissionKind]) async -> [PermissionKind] {
        var out: [PermissionKind] = []
        for kind in kinds where await !granted(kind) { out.append(kind) }
        return out
    }
}

/// Shows the App Store's in-app review sheet (#270). Apple decides whether the sheet appears
/// (it is quota'd, and never shown twice for one version) and says nothing either way, so there
/// is no result to read: it throws only when there was nowhere to ask from.
public protocol ReviewRequesting: Sendable {
    func requestReview() async throws
}

public struct NoReviewRequests: ReviewRequesting {
    public init() {}
    public func requestReview() async throws {}
}

public struct NoLockEnforcement: LockEnforcing {
    public init() {}
    public func refresh() async {}
}

public struct NoReminders: ReminderScheduling {
    public init() {}
    public func rescheduleAll() async {}
    public func clear() async {}
}

/// A fixed answer per permission, for previews and tests. `request` grants nothing.
public struct FixedPermissions: PermissionsSource {
    public var grantedKinds: Set<PermissionKind>

    public init(granted: Set<PermissionKind> = Set(PermissionKind.allCases)) { grantedKinds = granted }

    public func granted(_ kind: PermissionKind) async -> Bool { grantedKinds.contains(kind) }
    public func request(_ kind: PermissionKind) async -> Bool { grantedKinds.contains(kind) }
}
