import Testing
@testable import KeptCore

/// Port of `RequiredPermissionsTest`, on the iPhone's three permissions. The onboarding Continue
/// gate and its warning line as a pure function of what is granted (issue #40). The app answers
/// "is it granted" on a device, so this is the only place the matrix can be checked
/// deterministically.
///
/// Android has two gates: onboarding waits for usage access, the overlay and notifications; the
/// lock needs the first two. The iPhone has one: Screen Time access is all the lock needs and all
/// onboarding waits for, notifications are recommended, and the camera is for photo habits. So
/// where the Android tests deny notifications to hold the button back, here that leaves the
/// button alone, and the lines that name several permissions are read over the page's cards.
struct RequiredPermissionsTests {
    /// What the Continue button is still waiting for.
    private func missing(screenTime: Bool) -> [PermissionKind] {
        RequiredPermissions.missing(kinds: RequiredPermissions.onboardingGate) { kind in
            if kind != .screenTime { Issue.record("not part of the gate: \(kind)") }
            return screenTime
        }
    }

    /// What is off among the cards the permissions page shows.
    private func missingCards(screenTime: Bool, notifications: Bool, camera: Bool) -> [PermissionKind] {
        RequiredPermissions.missing(kinds: RequiredPermissions.cards) { kind in
            switch kind {
            case .screenTime: screenTime
            case .notifications: notifications
            case .camera: camera
            }
        }
    }

    /// Android: `notifications alone denied gates the button and names notifications only`. On
    /// iPhone notifications are not part of the gate, so the button is not held back; the line
    /// about them still names notifications only.
    @Test func notificationsAloneDeniedDoesNotGateTheButtonAndNamesNotificationsOnly() throws {
        let gate = missing(screenTime: true)
        #expect(gate == [])
        #expect(RequiredPermissions.continueLabel(gate) == "Continue")
        #expect(RequiredPermissions.onboardingWarning(gate) == nil)

        let m = missingCards(screenTime: true, notifications: false, camera: true)
        #expect(m == [.notifications])
        let warning = try #require(RequiredPermissions.onboardingWarning(m))
        #expect(warning.contains("notifications"), "\(warning)")
        #expect(!warning.contains("Screen Time access"), "\(warning)")
        #expect(!warning.contains("camera"), "\(warning)")
        // The lock itself still runs without this one, so the line must not claim nothing locks.
        #expect(!warning.contains("nothing locks"), "\(warning)")
    }

    /// Android: `usage access and notifications denied names both`.
    @Test func screenTimeAccessAndNotificationsDeniedNamesBoth() throws {
        let gate = missing(screenTime: false)
        #expect(gate == [.screenTime])
        #expect(RequiredPermissions.continueLabel(gate) == "Continue without the lock")
        #expect(RequiredPermissions.onboardingWarning(gate) == "Without Screen Time access nothing locks and days won't count. You can grant it later in Settings.")

        let m = missingCards(screenTime: false, notifications: false, camera: true)
        #expect(m == [.screenTime, .notifications])
        #expect(RequiredPermissions.continueLabel(m) == "Continue without the lock")
        let warning = try #require(RequiredPermissions.onboardingWarning(m))
        #expect(warning.contains("Screen Time access and notifications"), "\(warning)")
        #expect(warning.contains("nothing locks"), "\(warning)")
        #expect(!warning.contains("camera"), "\(warning)")
    }

    @Test func allThreeDeniedListsThemInDisplayOrder() {
        let m = missingCards(screenTime: false, notifications: false, camera: false)
        #expect(m == [.screenTime, .notifications, .camera])
        #expect(RequiredPermissions.names(m) == "Screen Time access, notifications and camera")
    }

    /// Android: `the lock gate is usage access and overlay only`.
    @Test func theLockGateIsScreenTimeAccessOnly() {
        // A denied notification permission is not a protection gap: iOS enforces the shield
        // itself, so nothing about the lock depends on notifications.
        #expect(RequiredPermissions.lockGate == [.screenTime])
        #expect(!RequiredPermissions.lockGate.contains(.notifications))
        // One gate on iPhone: onboarding waits for what the lock needs, and nothing more.
        #expect(RequiredPermissions.onboardingGate == RequiredPermissions.lockGate)
    }

    @Test func homeLockOffCopyNamesTheMissingLockPermissions() {
        #expect(RequiredPermissions.lockOffBody([.screenTime]) == "Screen Time access is off. Today won't count until it's back on.")
        // The iPhone's lock gate has one permission, so Home never asks for the line about two;
        // the wording for it is kept right all the same.
        #expect(
            RequiredPermissions.lockOffBody([.screenTime, .notifications])
                == "Screen Time access and notifications are off. Today won't count until they're back on."
        )
    }
}
