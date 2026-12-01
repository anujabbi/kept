import DeviceActivity
import ManagedSettings

/// Names the app and the lock extensions must agree on (docs/ios/IOS-PLAN.md, "Lock on iPhone").
///
/// Computed, not stored: Apple's name types are not `Sendable`, so they cannot be shared globals.
public enum LockNames {
    /// The one settings store every process writes shields to.
    public static var store: ManagedSettingsStore.Name { ManagedSettingsStore.Name("kept") }

    /// The Screen Time schedules the monitor extension is woken for.
    public enum Activity {
        /// Lock start to give-up time.
        public static var daily: DeviceActivityName { DeviceActivityName("kept.daily") }
        /// Night lockdown.
        public static var night: DeviceActivityName { DeviceActivityName("kept.night") }
        /// One-off, from the start of a break to its end.
        public static var breakEnd: DeviceActivityName { DeviceActivityName("kept.breakEnd") }
        /// Just after midnight, to run rollover with the app closed.
        public static var rollover: DeviceActivityName { DeviceActivityName("kept.rollover") }
    }
}
