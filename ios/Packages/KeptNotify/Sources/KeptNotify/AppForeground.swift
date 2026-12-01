// Port of core/AppForeground.kt.

import KeptData
import os

/// `ForegroundSignal` for the app (issue #9).
///
/// Android asks the process lifecycle. An iPhone app's scene state can only be read on the main
/// thread, and the question comes from wherever a tick lands, so the app shell tells this object
/// instead: `set(true)` when its scene is active or inactive, `set(false)` when it goes to the
/// background. It starts false, which is the truth for a process the system has just started in
/// the background to handle a "Mark done" button.
public final class AppForeground: ForegroundSignal {
    private let front = OSAllocatedUnfairLock(initialState: false)

    public init() {}

    public var isForeground: Bool { front.withLock { $0 } }

    public func set(_ foreground: Bool) {
        front.withLock { $0 = foreground }
    }
}
