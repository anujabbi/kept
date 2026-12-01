import Testing
@testable import KeptCore

/// Port of `GapEvidenceTest.kt`.
struct GapEvidenceTests {
    private typealias Kind = GapEvidence.Kind

    private let own = "com.example.kept"
    private func e(_ kind: GapEvidence.Kind, _ at: Int, _ pkg: String? = nil) -> GapEvidence.Event {
        GapEvidence.Event(kind: kind, atMillis: at, packageName: pkg)
    }

    /// Everything that is not KEPT or the dialer is lockable here.
    private func fold(_ events: GapEvidence.Event...) -> GapEvidence.Use {
        let own = own
        return GapEvidence.fold(events: events, ownPackage: own) { $0 != own && $0 != "com.android.dialer" }
    }

    @Test func screenOnWithTheKeyguardUpIsNotUse() {
        // Waking to check the time never unlocks anything, and the lock screen is not KEPT's fault.
        let use = fold(
            e(.keyguardShown, 100),
            e(.screenOn, 200),
            e(.screenOff, 300)
        )
        #expect(use.inUseAtMillis == [])
        #expect(!use.lockedAppResumed)
    }

    @Test func unlockingThePhoneIsUse() {
        let use = fold(e(.screenOn, 200), e(.keyguardHidden, 250))
        #expect(use.inUseAtMillis.contains(250))
    }

    @Test func screenOnWhileAlreadyUnlockedIsUse() {
        let use = fold(e(.keyguardHidden, 100), e(.screenOn, 200))
        #expect(use.inUseAtMillis.contains(200))
    }

    @Test func timeSpentInKEPTItselfIsNotUse() {
        // Opening KEPT to turn the lock back on must not be what marks the day unprotected.
        let use = fold(
            e(.appResumed, 100, own),
            e(.screenOn, 150),
            e(.keyguardHidden, 200),
            e(.appResumed, 250, own)
        )
        #expect(use.inUseAtMillis == [])
        #expect(!use.lockedAppResumed)
    }

    @Test func resumingALockedAppWhileUnlockedIsBothUseAndALockedAppResume() {
        let use = fold(
            e(.screenOn, 100),
            e(.keyguardHidden, 150),
            e(.appResumed, 200, "com.instagram.android")
        )
        #expect(use.lockedAppResumed)
        #expect(use.inUseAtMillis.contains(200))
    }

    @Test func anAllowlistedAppIsUseButNotALockedAppResume() {
        let use = fold(
            e(.screenOn, 100),
            e(.keyguardHidden, 150),
            e(.appResumed, 200, "com.android.dialer")
        )
        #expect(!use.lockedAppResumed)
        #expect(use.inUseAtMillis.contains(200))
    }

    @Test func aLockedAppResumedBehindTheKeyguardStillCountsAsALockedAppResume() {
        // Usage events can arrive out of the user's control; the app did come to the foreground.
        let use = fold(e(.keyguardShown, 100), e(.appResumed, 200, "com.instagram.android"))
        #expect(use.lockedAppResumed)
        #expect(use.inUseAtMillis == [])
    }

    @Test func lockingThePhoneAgainEndsTheUse() {
        let use = fold(
            e(.keyguardHidden, 100),
            e(.screenOff, 200),
            e(.keyguardShown, 210),
            e(.screenOn, 300),
            e(.appResumed, 320, "com.instagram.android")
        )
        #expect(use.inUseAtMillis == [100])
    }

    @Test func useTimestampsComeBackInOrder() {
        let use = fold(
            e(.keyguardHidden, 400),
            e(.screenOn, 100),
            e(.keyguardHidden, 200)
        )
        #expect(use.inUseAtMillis == use.inUseAtMillis.sorted())
    }
}
