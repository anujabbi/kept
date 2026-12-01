// Port of the Android app's `core/domain/Models.kt`. `SprigForm` is in its own file.

public enum ProofType: String, CaseIterable, Sendable {
    case manual = "MANUAL"
    case photo = "PHOTO"
}

/// Sprig's six Daybreak poses (spec, Sprig (Daybreak), Poses).
public enum SprigPose: CaseIterable, Sendable {
    case idle, cheer, `guard`, droop, wave, sleep
}

/// Persistent state of the creature and the streak.
public struct SprigState: Equatable, Sendable {
    public var level: Int
    public var streakDays: Int
    public var bestStreak: Int
    public var shieldAvailable: Bool
    public var shieldWeekKey: String
    public var lastRolloverDate: LocalDate?
    public var wilted: Bool
    /// ISO date of the day whose completion granted the same-day level, or nil. Stored rather than
    /// recomputed so an undo can only take back a level that was actually given (issue #7).
    public var levelGrantedDate: String?

    public init(
        level: Int = 1,
        streakDays: Int = 0,
        bestStreak: Int = 0,
        shieldAvailable: Bool = true,
        shieldWeekKey: String = "",
        lastRolloverDate: LocalDate? = nil,
        wilted: Bool = false,
        levelGrantedDate: String? = nil
    ) {
        self.level = level
        self.streakDays = streakDays
        self.bestStreak = bestStreak
        self.shieldAvailable = shieldAvailable
        self.shieldWeekKey = shieldWeekKey
        self.lastRolloverDate = lastRolloverDate
        self.wilted = wilted
        self.levelGrantedDate = levelGrantedDate
    }

    /// The form is derived from the streak, never stored.
    public var form: SprigForm { SprigForm.forStreak(streakDays) }
}
