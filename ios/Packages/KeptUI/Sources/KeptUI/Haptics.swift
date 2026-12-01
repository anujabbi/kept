// Port of core/ui/Haptics.kt.

#if canImport(UIKit)
import UIKit
#endif

/// Daybreak's light haptics (spec, Haptics). Ticking a habit confirms; a Sprig hop ticks;
/// unticking is silent, so there is no call for it. On a Mac both do nothing.
@MainActor
public struct Haptics {
    public init() {}

    /// Android's `CONFIRM`: the success notification, two quick taps.
    public func habitTicked() {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    /// Android's `CLOCK_TICK`: the selection tick.
    public func sprigHop() {
        #if canImport(UIKit)
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
    }
}

/// The haptics a view uses; there is no view to tie them to here, so this is `Haptics()`.
@MainActor
public func rememberHaptics() -> Haptics { Haptics() }
