// Port of core/domain/Promise.kt.

/// The promise screen (#218): one full-screen sentence with tappable blanks, "I will [exercise]
/// for [30] [minutes], [4 days a week].", used by onboarding, Settings → add or edit a habit, and
/// Settings → add or edit a weekly goal. Every rule here is pure; the screen only draws it.
public enum PromiseCopy {
    public static let nbsp: Character = "\u{00A0}"

    public static let label = "Your promise"
    public static let cancel = "Cancel"
    public static let done = "Done"
    public static let iWill = "I will"
    public static let `for` = "for"

    /// The last activity on the list; it turns the blank into a text field.
    public static let somethingElse = "Something else…"
    public static let typeYourOwn = "type your own"

    /// What the empty activity field shows.
    public static let placeholder = "something"

    /// The one line under the sentence, for a weekly promise only.
    public static let weekLine = "Week starts on Sunday."

    /// The days list's line when the last every-day habit is edited (#236): it cannot become weekly,
    /// as Home and the lock need one every-day habit.
    public static let keepOneDaily = "Keep at least one habit every day."

    // What VoiceOver calls each blank.
    public static let activity = "Activity"
    public static let amount = "Amount"
    public static let unit = "Unit"
    public static let days = "How often"

    /// The unit as the sentence reads it: "minutes", "pages", "times", "glasses"; singular for one.
    public static func unitWord(unit: String, amount: Int) -> String {
        switch unit {
        case HabitDraft.min: amount == 1 ? "minute" : "minutes"
        case HabitDraft.pages: amount == 1 ? "page" : "pages"
        case HabitDraft.times: amount == 1 ? "time" : "times"
        case HabitDraft.glasses: amount == 1 ? "glass" : "glasses"
        default: unit
        }
    }

    /// The units list: "minutes", "pages", "times", "glasses".
    public static func unitOption(_ unit: String) -> String { unitWord(unit: unit, amount: 2) }

    /// The days blank: "every day", "4 days a week", "1 day a week".
    public static func days(_ days: Int?) -> String {
        guard let days else { return "every day" }
        return WeeklyGoalCopy.days(days)
    }

    /// The days list: "Every day", then "6 days a week" down to "1 day a week".
    public static func daysOption(_ days: Int?) -> String {
        guard let days else { return "Every day" }
        return WeeklyGoalCopy.days(days)
    }
}

/// One activity on the promise's list: what it fills in. Tidy room is proved with a photo, so it has no amount.
public struct PromisePreset: Equatable, Sendable {
    public var title: String
    public var target: Int
    public var unit: String
    public var photo: Bool

    public init(title: String, target: Int, unit: String, photo: Bool = false) {
        self.title = title
        self.target = target
        self.unit = unit
        self.photo = photo
    }
}

/// The four blanks of the sentence.
public enum PromiseBlank: CaseIterable, Sendable {
    case activity, amount, unit, days

    public var label: String {
        switch self {
        case .activity: PromiseCopy.activity
        case .amount: PromiseCopy.amount
        case .unit: PromiseCopy.unit
        case .days: PromiseCopy.days
        }
    }
}

/// A piece of the sentence: plain words, or a blank with its value and the punctuation after it.
public enum PromisePart: Equatable, Sendable {
    case words(text: String)
    case blank(blank: PromiseBlank, value: String, after: String = "")
}

/// What the promise holds while the person fills it in. `days` nil is every day (a daily habit);
/// 1 to 6 (7 only for a goal saved before #218) is a weekly goal. A `photo` promise (Tidy room,
/// or a saved photo habit) has no amount or unit blank. `custom` is "Something else…": the
/// activity blank is a text field.
public struct PromiseDraft: Equatable, Sendable {
    public var activity: String
    public var target: Int
    public var unit: String
    public var days: Int?
    public var photo: Bool
    public var custom: Bool

    public init(
        activity: String,
        target: Int = HabitDraft.unitStart[HabitDraft.min] ?? 20,
        unit: String = HabitDraft.min,
        days: Int? = nil,
        photo: Bool = false,
        custom: Bool = false
    ) {
        self.activity = activity
        self.target = target
        self.unit = unit
        self.days = days
        self.photo = photo
        self.custom = custom
    }

    /// The activity as it will be saved: trimmed, at most `HabitDraft.maxTitle` characters, and
    /// starting with a capital as every habit does ("walk the dog" is saved as "Walk the dog").
    public var name: String { KotlinText.uppercaseFirstChar(KotlinText.trim(activity)) }

    /// Done needs an activity.
    public var canSave: Bool { !name.isEmpty }

    public var weekly: Bool { days != nil }

    /// The sentence, blank by blank (#218): the joining word follows the unit, and a photo promise has no amount.
    public var parts: [PromisePart] {
        var parts: [PromisePart] = [.words(text: PromiseCopy.iWill)]
        let activityText = name.isEmpty ? PromiseCopy.placeholder : WeeklyLockCopy.inSentence(name)
        if photo {
            parts.append(.blank(blank: .activity, value: activityText, after: ","))
        } else {
            parts.append(.blank(blank: .activity, value: activityText))
            if unit == HabitDraft.min { parts.append(.words(text: PromiseCopy.for)) }
            parts.append(.blank(blank: .amount, value: String(target)))
            parts.append(.blank(blank: .unit, value: PromiseCopy.unitWord(unit: unit, amount: target), after: ","))
        }
        parts.append(.blank(blank: .days, value: PromiseCopy.days(days), after: "."))
        return parts
    }

    /// The sentence as one line: "I will exercise for 30 minutes, 4 days a week."
    public var sentence: String {
        parts.map { part in
            switch part {
            case let .words(text): text
            case let .blank(_, value, after): value + after
            }
        }.joined(separator: " ")
    }

    /// The line under the sentence: the week's start for a weekly promise, nothing for a daily habit.
    public var line: String? { weekly ? PromiseCopy.weekLine : nil }

    /// The activity list's ticked row: the preset this is, or none for "Something else…".
    public var preset: PromisePreset? { custom ? nil : PromiseRules.presets.first { $0.title == name } }

    /// A preset fills the activity, its amount and unit, and whether a photo proves it.
    public func pick(_ p: PromisePreset) -> PromiseDraft {
        var picked = self
        picked.activity = p.title
        picked.target = p.target
        picked.unit = p.unit
        picked.photo = p.photo
        picked.custom = false
        return picked
    }

    /// "Something else…": an empty text field, no photo; the amount and the days stay.
    public func somethingElse() -> PromiseDraft {
        var other = self
        if photo {
            other.target = HabitDraft.unitStart[HabitDraft.min] ?? 20
            other.unit = HabitDraft.min
        }
        other.activity = ""
        other.photo = false
        other.custom = true
        return other
    }

    /// The text field stops at `HabitDraft.maxTitle` characters, typed or pasted.
    public func withActivity(_ text: String) -> PromiseDraft {
        var changed = self
        changed.activity = KotlinText.take(text, HabitDraft.maxTitle)
        return changed
    }

    public func withTarget(_ n: Int) -> PromiseDraft {
        var changed = self
        changed.target = min(max(n, 1), HabitDraft.maxTarget)
        return changed
    }

    /// A new unit starts at its own value (minutes 20, pages 10, times 1, glasses 8).
    public func withUnit(_ u: String) -> PromiseDraft {
        if u == unit { return self }
        var changed = self
        changed.unit = u
        changed.target = HabitDraft.unitStart[u] ?? target
        return changed
    }

    public func withDays(_ d: Int?) -> PromiseDraft {
        var changed = self
        changed.days = d.map { min(max($0, WeeklyGoalRules.minDays), WeeklyGoalRules.maxDays) }
        return changed
    }

    /// The amounts the list offers for this unit, with the current one if it is not among them.
    public var amounts: [Int] { PromiseRules.amounts(unit: unit, current: target) }

    /// The days the list offers: every day, then 6 down to 1, and 7 only for a goal that has it.
    public var dayChoices: [Int?] { PromiseRules.dayChoices(days) }

    /// The icon the habit or goal will get (`HabitIconRules`).
    public var iconKey: String { HabitIconRules.forName(name) }

    /// As a daily habit: what Settings and onboarding save for every day.
    public func habit() -> HabitDraft { HabitDraft(title: name, target: target, unit: unit, photo: photo) }

    /// A weekly goal's target: none for a photo promise, as weekly goals have no photo proof (#205).
    public var goalTarget: Int? { photo ? nil : target }
    public var goalUnit: String? { photo ? nil : unit }
}

public enum PromiseRules {
    /// The activity list, in order; "Something else…" follows.
    public static let presets = [
        PromisePreset(title: "Exercise", target: 30, unit: HabitDraft.min),
        PromisePreset(title: "Read", target: 10, unit: HabitDraft.pages),
        PromisePreset(title: "Practice", target: 20, unit: HabitDraft.min),
        PromisePreset(title: "Study", target: 45, unit: HabitDraft.min),
        PromisePreset(title: "Tidy room", target: 1, unit: HabitDraft.photoUnit, photo: true),
    ]

    public static let units = HabitDraft.units

    /// The amount lists (#218): short, and fitted to the unit.
    private static let amountLists: [String: [Int]] = [
        HabitDraft.min: [5, 10, 15, 20, 30, 45, 60, 90],
        HabitDraft.pages: [5, 10, 20, 30, 50],
        HabitDraft.times: Array(1...10),
        HabitDraft.glasses: Array(1...10),
    ]

    /// `unit`'s list, with `current` added in order when a saved habit has an amount the list lacks.
    public static func amounts(unit: String, current: Int) -> [Int] {
        let base = amountLists[unit] ?? amountLists[HabitDraft.min] ?? []
        return base.contains(current) ? base : (base + [current]).sorted()
    }

    /// Every day first, then 6 down to 1; a goal saved at 7 days a week keeps 7 on its list.
    public static func dayChoices(_ current: Int?) -> [Int?] {
        [nil] + (current == WeeklyGoalRules.maxDays ? [WeeklyGoalRules.maxDays] : []) + [6, 5, 4, 3, 2, 1]
    }

    /// A new promise starts on the first activity not already kept, or on an empty "Something else…".
    public static func fresh(taken: some Collection<String>, days: Int?) -> PromiseDraft {
        let p = presets.first { preset in !taken.contains { KotlinText.equalsIgnoreCase($0, preset.title) } }
        let base = PromiseDraft(activity: "", days: days)
        guard let p else { return base.somethingElse() }
        return base.pick(p)
    }

    /// A saved daily habit, filled in. A legacy one-tap habit (unit "check-in") reads as once: 1 time.
    /// A name that is not a preset is "Something else…", so its blank is the text field.
    public static func ofHabit(title: String, proof: ProofType, target: Int, unit: String) -> PromiseDraft {
        let photo = proof == .photo
        let t: Int
        let u: String
        if photo {
            t = HabitDraft.unitStart[HabitDraft.min] ?? 20
            u = HabitDraft.min
        } else if !HabitDraft.units.contains(unit) {
            t = 1
            u = HabitDraft.times
        } else {
            t = min(max(target, 1), HabitDraft.maxTarget)
            u = unit
        }
        return PromiseDraft(
            activity: title, target: t, unit: u, days: nil, photo: photo,
            custom: !presets.contains { $0.title == title }
        )
    }

    /// A saved weekly goal, filled in. One with no target is a photo goal (Tidy room) or one set
    /// before targets (#206): the latter starts at its preset's target or 20 minutes, and saving
    /// writes it, as before.
    public static func ofGoal(title: String, days: Int, target: Int?, unit: String?) -> PromiseDraft {
        let preset = presets.first { $0.title == title }
        if let target, let unit, HabitDraft.units.contains(unit) {
            return PromiseDraft(
                activity: title, target: min(max(target, 1), HabitDraft.maxTarget), unit: unit, days: days,
                custom: preset == nil
            )
        }
        guard let preset else { return PromiseDraft(activity: title, days: days, custom: true) }
        if preset.photo { return PromiseDraft(activity: title, days: days, photo: true) }
        return PromiseDraft(activity: title, target: preset.target, unit: preset.unit, days: days)
    }
}

/// What the days list lets the person pick, and the line under it when something is off: at three
/// weekly goals the weekly choices are off (`WeeklyGoalCopy.limitReached`); at ten every-day
/// habits "Every day" is (`HabitLimits.limitReached`). A saved habit or goal may switch kind
/// (#236) under the same limits; its own kind is always on.
public struct PromiseLimits: Equatable, Sendable {
    public var everyDay: Bool
    public var weekly: Bool
    public var line: String?

    public init(everyDay: Bool = true, weekly: Bool = true, line: String? = nil) {
        self.everyDay = everyDay
        self.weekly = weekly
        self.line = line
    }

    public func allows(_ days: Int?) -> Bool { days == nil ? everyDay : weekly }

    /// `d` moved onto a choice it may have: a new promise that opens on an off choice takes the other kind.
    public func fit(_ d: PromiseDraft) -> PromiseDraft {
        if allows(d.days) { return d }
        if d.days == nil { return d.withDays(WeeklyGoalRules.defaultDays) }
        return d.withDays(nil)
    }

    /// A new promise beside `daily` every-day habits and `weekly` weekly goals (the one being made not counted).
    public static func new(daily: Int, weekly: Int) -> PromiseLimits {
        let canWeekly = WeeklyGoalRules.canAdd(weekly)
        let canDaily = HabitLimits.canAdd(daily)
        let line: String? = !canWeekly ? WeeklyGoalCopy.limitReached : !canDaily ? HabitLimits.limitReached : nil
        return PromiseLimits(everyDay: canDaily, weekly: canWeekly, line: line)
    }

    /// A saved daily habit, one of `daily` every-day habits beside `weekly` weekly goals: it may
    /// become weekly while there is room for a goal and it is not the last every-day habit.
    public static func savedHabit(daily: Int, weekly: Int) -> PromiseLimits {
        let room = WeeklyGoalRules.canAdd(weekly)
        let notLast = HabitLimits.canRemove(daily)
        let line: String? = !room ? WeeklyGoalCopy.limitReached : !notLast ? PromiseCopy.keepOneDaily : nil
        return PromiseLimits(everyDay: true, weekly: room && notLast, line: line)
    }

    /// A saved weekly goal beside `daily` every-day habits: it may become every day while there is room for a habit.
    public static func savedGoal(_ daily: Int) -> PromiseLimits {
        let room = HabitLimits.canAdd(daily)
        return PromiseLimits(everyDay: room, weekly: true, line: room ? nil : HabitLimits.limitReached)
    }
}
