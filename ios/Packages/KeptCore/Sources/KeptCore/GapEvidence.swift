// Port of core/domain/GapEvidence.kt.

/// Turns a window of usage events into the two facts `GapRules` needs: when the phone was genuinely
/// being used, and whether a lockable app was resumed (issue #2).
///
/// Kept pure and separate from the platform plumbing so the exclusions can be tested. Two of them
/// matter, because both would otherwise blame the user for KEPT's failure:
///
/// - Screen-on time spent at the keyguard is not use. Waking a phone to check the time unlocks
///   nothing, and nothing the lock covers can be reached from the lock screen.
/// - Time spent in KEPT itself is not use. Opening KEPT to turn the lock back on must not be the
///   thing that marks the day unprotected.
public enum GapEvidence {
    public enum Kind: CaseIterable, Sendable {
        case screenOn, screenOff, keyguardShown, keyguardHidden, appResumed
    }

    public struct Event: Equatable, Sendable {
        public var kind: Kind
        public var atMillis: Int
        public var packageName: String?

        public init(kind: Kind, atMillis: Int, packageName: String? = nil) {
            self.kind = kind
            self.atMillis = atMillis
            self.packageName = packageName
        }
    }

    public struct Use: Equatable, Sendable {
        /// Ordered moments the phone was in use: screen on, keyguard down, not KEPT's own UI.
        public var inUseAtMillis: [Int]
        public var lockedAppResumed: Bool

        public init(inUseAtMillis: [Int], lockedAppResumed: Bool) {
            self.inUseAtMillis = inUseAtMillis
            self.lockedAppResumed = lockedAppResumed
        }
    }

    /// `isProtected` answers whether the lock covers a package — in practice
    /// `LockPolicy.isProtectedPackage` bound to the current snapshot.
    public static func fold(events: [Event], ownPackage: String, isProtected: (String) -> Bool) -> Use {
        var inUse: [Int] = []
        var lockedApp = false
        // Unknown until an event says otherwise: a window that starts mid-use should not be
        // written off as locked.
        var keyguardShowing = false
        var screenOn = true
        var foreground: String?

        func usable() -> Bool { screenOn && !keyguardShowing && foreground != ownPackage }

        // By time; events at the same millisecond keep the order they came in.
        let ordered = events.enumerated()
            .sorted { ($0.element.atMillis, $0.offset) < ($1.element.atMillis, $1.offset) }
            .map(\.element)
        for e in ordered {
            switch e.kind {
            case .screenOff:
                screenOn = false
            case .keyguardShown:
                keyguardShowing = true
            case .screenOn:
                screenOn = true
                if usable() { inUse.append(e.atMillis) }
            case .keyguardHidden:
                keyguardShowing = false
                // Unlocking is the clearest "I am using this phone" there is.
                if usable() { inUse.append(e.atMillis) }
            case .appResumed:
                guard let pkg = e.packageName else { continue }
                foreground = pkg
                if pkg == ownPackage { continue }
                // An app coming to the foreground is a resume whatever the screen was doing;
                // only the "was the phone in use" half is gated.
                if isProtected(pkg) { lockedApp = true }
                if usable() { inUse.append(e.atMillis) }
            }
        }
        return Use(inUseAtMillis: inUse, lockedAppResumed: lockedApp)
    }
}
