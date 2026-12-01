/// Evolution forms, ordered by rarity. `streakThreshold` is the streak length at which the form
/// becomes the displayed form. Port of `SprigForm` in the Android app's `core/domain/Models.kt`.
public enum SprigForm: Int, CaseIterable, Sendable {
    case sprig = 1, bud, bloom, thicket, grove, ancient, celestial

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .sprig: "Sprig"
        case .bud: "Bud"
        case .bloom: "Bloom"
        case .thicket: "Thicket"
        case .grove: "Grove"
        case .ancient: "Ancient"
        case .celestial: "Celestial"
        }
    }

    public var streakThreshold: Int {
        switch self {
        case .sprig: 0
        case .bud: 3
        case .bloom: 7
        case .thicket: 14
        case .grove: 30
        case .ancient: 60
        case .celestial: 100
        }
    }

    public var tagline: String {
        switch self {
        case .sprig: "Every promise starts small."
        case .bud: "Three days. Something is growing."
        case .bloom: "A whole week kept."
        case .thicket: "Two weeks. Roots are deep now."
        case .grove: "A month of promises kept."
        case .ancient: "Sixty days. Older than most habits."
        case .celestial: "One hundred days. Beyond ordinary."
        }
    }

    /// The form shown at a streak of `streak` days.
    public static func forStreak(_ streak: Int) -> SprigForm {
        allCases.last { $0.streakThreshold <= streak } ?? .sprig
    }

    /// The form after `form`, or nil at the final form.
    public static func next(after form: SprigForm) -> SprigForm? {
        allCases.first { $0.streakThreshold > form.streakThreshold }
    }

    public static func fromId(_ id: Int) -> SprigForm { SprigForm(rawValue: id) ?? .sprig }
}
