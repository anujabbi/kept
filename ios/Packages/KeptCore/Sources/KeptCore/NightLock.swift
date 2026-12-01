// Port of core/domain/NightLock.kt.

private let minutesInDay = 24 * 60

/// `Math.floorMod`: the remainder that takes the sign of `b`, so a negative `a` wraps upwards.
private func floorMod(_ a: Int, _ b: Int) -> Int { ((a % b) + b) % b }

/// The night lockdown window (issue #164): from a shutdown time until morning, every night. Minutes
/// of the day, start inclusive and end exclusive, and it usually wraps midnight. Midnight is 0.
public enum NightWindow {
    public static let defaultFrom = 23 * 60
    public static let defaultUntil = 7 * 60

    public static let minMinutes = 60
    public static let maxMinutes = 12 * 60

    /// Minutes from `from` forward to `until`, past midnight if need be. 0 when they are equal.
    public static func lengthMinutes(from: Int, until: Int) -> Int { floorMod(until - from, minutesInDay) }

    /// 1 to 12 hours long, so the end can never equal the start.
    public static func isValid(from: Int, until: Int) -> Bool {
        (minMinutes...maxMinutes).contains(lengthMinutes(from: from, until: until))
    }

    /// What an editor says about a window it will not set, or nil when it may.
    public static func error(from: Int, until: Int) -> String? {
        isValid(from: from, until: until) ? nil : SettingsCopy.nightWindowError
    }

    /// True when every minute the old window locked is still locked by the new one. A change that
    /// does not cover the old window (a later start, an earlier end) can open a lock that is
    /// holding right now, so it asks first.
    public static func covers(newFrom: Int, newUntil: Int, oldFrom: Int, oldUntil: Int) -> Bool {
        floorMod(oldFrom - newFrom, minutesInDay) + lengthMinutes(from: oldFrom, until: oldUntil)
            <= lengthMinutes(from: newFrom, until: newUntil)
    }
}

/// The three stored night lockdown values. Off, 11:00 pm to 7:00 am, until the user says otherwise.
public struct NightSetting: Equatable, Sendable {
    public var enabled: Bool
    public var fromMinute: Int
    public var untilMinute: Int

    public init(enabled: Bool = false, fromMinute: Int = NightWindow.defaultFrom, untilMinute: Int = NightWindow.defaultUntil) {
        self.enabled = enabled
        self.fromMinute = fromMinute
        self.untilMinute = untilMinute
    }
}

/// What one change in the Night lockdown group does: the setting to store, and the question to ask
/// first when night lockdown is holding the phone right now (`confirm`; nil when the change
/// cannot open a held lock). Each factory is nil when there is nothing to store: the value is the
/// one already saved, or the window would break the 1 to 12 hour rule.
public struct NightEdit: Equatable, Sendable {
    public var result: NightSetting
    public var confirm: String?

    public init(result: NightSetting, confirm: String?) {
        self.result = result
        self.confirm = confirm
    }

    public static func `switch`(current: NightSetting, on: Bool) -> NightEdit? {
        if on == current.enabled { return nil }
        var changed = current
        changed.enabled = on
        return NightEdit(result: changed, confirm: on ? nil : SettingsCopy.nightOffWhileLocked)
    }

    public static func start(current: NightSetting, picked: Int) -> NightEdit? {
        window(current: current, from: picked, until: current.untilMinute, ask: SettingsCopy.nightStartWhileLocked)
    }

    public static func end(current: NightSetting, picked: Int) -> NightEdit? {
        window(current: current, from: current.fromMinute, until: picked, ask: SettingsCopy.nightEndWhileLocked)
    }

    private static func window(current: NightSetting, from: Int, until: Int, ask: String) -> NightEdit? {
        if from == current.fromMinute && until == current.untilMinute { return nil }
        if !NightWindow.isValid(from: from, until: until) { return nil }
        var changed = current
        changed.fromMinute = from
        changed.untilMinute = until
        let covers = NightWindow.covers(newFrom: from, newUntil: until, oldFrom: current.fromMinute, oldUntil: current.untilMinute)
        return NightEdit(result: changed, confirm: covers ? nil : ask)
    }
}

/// The two time sliders (issue #218): "Shutdown at" from 8:00 pm to 2:00 am and "Phone back at"
/// from 5:00 am to 10:00 am, both in 15 minute steps. A slider position is a step index from the
/// left end. Picking one end keeps the window inside `NightWindow`'s 1 to 12 hour rule by moving
/// the other end, so the pair the sliders show can always be saved.
public enum NightSliders {
    public static let stepMin = 15

    /// "Shutdown at": 8:00 pm, then 24 steps to 2:00 am.
    public static let fromFirst = 20 * 60
    public static let fromSteps = 24

    /// "Phone back at": 5:00 am, then 20 steps to 10:00 am.
    public static let untilFirst = 5 * 60
    public static let untilSteps = 20

    /// The labels under each slider, with where they sit (0 at the left end, 1 at the right).
    public static let fromLabels: [(Double, String)] = [(0, "8 pm"), (1.0 / 3, "10 pm"), (2.0 / 3, "midnight"), (1, "2 am")]
    public static let untilLabels: [(Double, String)] = [(0, "5 am"), (0.5, "7:30 am"), (1, "10 am")]

    public static func fromAt(_ index: Int) -> Int { (fromFirst + min(max(index, 0), fromSteps) * stepMin) % minutesInDay }
    public static func untilAt(_ index: Int) -> Int { untilFirst + min(max(index, 0), untilSteps) * stepMin }

    /// The step nearest `minute` on the shutdown slider; a time outside it goes to the nearer end.
    public static func fromIndex(_ minute: Int) -> Int { indexOf(minute: minute, first: fromFirst, steps: fromSteps) }
    public static func untilIndex(_ minute: Int) -> Int { indexOf(minute: minute, first: untilFirst, steps: untilSteps) }

    private static func indexOf(minute: Int, first: Int, steps: Int) -> Int {
        let span = steps * stepMin
        let off = floorMod(minute - first, minutesInDay)
        // Rounded in single precision, as Android does.
        if off <= span { return min(max(Int((Float(off) / Float(stepMin)).rounded()), 0), steps) }
        // Outside: whichever end is closer around the clock.
        return off - span <= minutesInDay - off ? steps : 0
    }

    /// A new shutdown time; the morning end comes earlier if the night would pass 12 hours.
    public static func pickFrom(w: NightSetting, from: Int) -> NightSetting {
        let until = NightWindow.lengthMinutes(from: from, until: w.untilMinute) > NightWindow.maxMinutes
            ? (from + NightWindow.maxMinutes) % minutesInDay
            : w.untilMinute
        var picked = w
        picked.fromMinute = from
        picked.untilMinute = until
        return picked
    }

    /// A new morning end; the shutdown time comes later if the night would pass 12 hours.
    public static func pickUntil(w: NightSetting, until: Int) -> NightSetting {
        let from = NightWindow.lengthMinutes(from: w.fromMinute, until: until) > NightWindow.maxMinutes
            ? floorMod(until - NightWindow.maxMinutes, minutesInDay)
            : w.fromMinute
        var picked = w
        picked.fromMinute = from
        picked.untilMinute = until
        return picked
    }
}

/// The shutdown step and the "Starts at" dialog (issue #218). Final; do not reword here.
public enum NightCopy {
    public static let shutdownAt = "Shutdown at"
    public static let phoneBackAt = "Phone back at"

    /// The large time: "11:00 pm", "Midnight".
    public static func big(_ minute: Int) -> String { SettingsCopy.nightTime(minute) }

    /// A time inside a sentence: "11:00 pm", "midnight".
    public static func inSentence(_ minute: Int) -> String { minute == 0 ? "midnight" : OnboardingCopy.time(minute) }

    /// Under the shutdown step's sliders, split around the bold times.
    public static func shutdownSentence(from: Int, until: Int) -> [(String, Bool)] {
        [
            ("From ", false), (inSentence(from), true), (" to ", false), (inSentence(until), true),
            (", apps stay locked. Phone, messages and maps still work.", false),
        ]
    }

    /// Under the "Starts at" slider: "Apps lock from 11:00 pm until 7:00 am."
    public static func startSentence(from: Int, until: Int) -> [(String, Bool)] {
        [("Apps lock from ", false), (inSentence(from), true), (" until ", false), (inSentence(until), true), (".", false)]
    }
}
