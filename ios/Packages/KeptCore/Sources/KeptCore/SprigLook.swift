// Port of the Android app's `core/domain/SprigLook.kt`.

/// What Sprig wears. The names follow the outfit groups in `SprigA.dc.html`.
public enum SprigOutfit: CaseIterable, Sendable {
    case none, scarf, sweater, both, crown, sage, star

    public var description: String {
        switch self {
        case .none: "none"
        case .scarf: "a red striped scarf"
        case .sweater: "a yellow cardigan"
        case .both: "a scarf and a cardigan"
        case .crown: "a leaf crown"
        case .sage: "round glasses and a white beard"
        case .star: "a starry cape and a gold halo"
        }
    }
}

/// How each form looks and which pose each app state shows (spec, Sprig (Daybreak)). Pure so it
/// stays testable; the drawing lives in KeptUI.
public enum SprigLook {
    /// Sprout stage: 0 nub, 1 one leaf, 2 two leaves, 3 two leaves and a flower.
    public static func stage(_ form: SprigForm) -> Int {
        switch form {
        case .sprig: 0
        case .bud: 1
        default: 3
        }
    }

    public static func outfit(_ form: SprigForm) -> SprigOutfit {
        switch form {
        case .sprig: SprigOutfit.none
        case .bud: .scarf
        case .bloom: .sweater
        case .thicket: .both
        case .grove: .crown
        case .ancient: .sage
        case .celestial: .star
        }
    }

    /// The pose for an app state. The lock screen always guards; otherwise a wilted Sprig droops,
    /// a day finished on time cheers, and anything else is idle.
    public static func pose(onLockScreen: Bool = false, wilted: Bool = false, allDone: Bool = false) -> SprigPose {
        if onLockScreen { return .guard }
        if wilted { return .droop }
        if allDone { return .cheer }
        return .idle
    }

    /// The mood word VoiceOver reads: "Sprig, {form}, {mood}".
    public static func mood(pose: SprigPose, wilted: Bool = false) -> String {
        if wilted { return "wilting" }
        switch pose {
        case .idle: return "happy"
        case .cheer: return "cheering"
        case .guard: return "guarding"
        case .droop: return "sad"
        case .wave: return "waving"
        case .sleep: return "asleep"
        }
    }

    public static func contentDescription(form: SprigForm, pose: SprigPose, wilted: Bool = false) -> String {
        "Sprig, \(form.displayName), \(mood(pose: pose, wilted: wilted))"
    }
}
