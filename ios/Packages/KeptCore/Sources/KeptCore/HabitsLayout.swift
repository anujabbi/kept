// Port of core/domain/HabitsLayout.kt.

/// Edit habit copy (spec, Habits), on the promise (#218). Final; do not reword here.
public enum HabitsCopy {
    public static let nbsp: Character = "\u{00A0}"

    // Edit habit, on the promise (#218)
    public static let remove = "Remove habit"

    /// The existing copy for the last habit, which cannot be removed (from the old habits page).
    public static let keepOne = "Keep at least one habit. Remove this one after adding another."

    /// The existing lock-window confirm for removing a habit (issue #1).
    public static let removeWhileLocked = "Your apps are locked right now. Removing this habit opens them early. Still remove it?"
}

/// A daily habit as it will be saved: the name, how much (a `target` in a `unit`) and whether a
/// photo proves it. The promise (#218) makes one for "every day".
public struct HabitDraft: Equatable, Sendable {
    public var title: String
    public var target: Int
    public var unit: String
    public var photo: Bool

    public init(title: String = "", target: Int = HabitDraft.unitStart[HabitDraft.min] ?? 20, unit: String = HabitDraft.min, photo: Bool = false) {
        self.title = title
        self.target = target
        self.unit = unit
        self.photo = photo
    }

    /// The name as it will be saved: trimmed.
    public var name: String { KotlinText.trim(title) }

    /// The icon key for this name (`HabitIconRules`).
    public var iconKey: String { HabitIconRules.forName(name) }

    /// What is stored: a photo habit is 1 "photo", as the old editor saved it.
    public var proof: ProofType { photo ? .photo : .manual }
    public var savedTarget: Int { photo ? 1 : target }
    public var savedUnit: String { photo ? HabitDraft.photoUnit : unit }

    public static let min = "min"
    public static let pages = "pages"
    public static let times = "times"
    public static let glasses = "glasses"
    public static let photoUnit = "photo"

    /// Legacy one-tap unit, no amount; no longer offered for new habits.
    public static let checkIn = "check-in"

    /// The old editor's limits: 28 characters, three digits.
    public static let maxTitle = 28
    public static let maxTarget = 999

    public static let units = [min, pages, times, glasses]

    /// Where a new unit starts: min 20, pages 10, times 1, glasses 8.
    public static let unitStart = [min: 20, pages: 10, times: 1, glasses: 8]

    /// "20 min", "10 pages", "3 times"; one time (or one check-in) reads "Once a day", and one
    /// page or glass is singular. Joined by a no-break space so it never wraps.
    public static func amount(target: Int, unit: String) -> String {
        if target == 1 && (unit == times || unit == checkIn) { return "Once a day" }
        if target == 1 && unit == pages { return "1\(HabitsCopy.nbsp)page" }
        if target == 1 && unit == glasses { return "1\(HabitsCopy.nbsp)glass" }
        return "\(target)\(HabitsCopy.nbsp)\(unit)"
    }
}

/// The habit's icon, chosen from its name (spec, Habits): the first rule with a keyword that
/// starts any word of the name wins ("Reading" is a book, "Practice guitar" a note), and a name
/// no rule knows gets the pencil. Keys are the habit icon set's keys.
public enum HabitIconRules {
    public static let fallback = "write"

    /// In order: the activity rules come before tidy, so "Read in my room" is a book, not a broom.
    public static let rules: [(String, [String])] = [
        ("sleep", ["sleep", "bedtime", "nap", "wake"]),
        ("water", ["water", "drink", "hydrat", "glass"]),
        ("book", ["read", "book", "novel", "page"]),
        ("music", ["practi", "guitar", "piano", "music", "sing", "violin", "drum", "instrument", "song"]),
        ("study", ["study", "homework", "revis", "learn", "school", "class", "math", "language", "spanish", "french", "code", "coding", "duolingo"]),
        ("gym", ["gym", "workout", "lift", "weight", "push", "squat", "plank", "sit-up", "situp"]),
        ("run", ["exercis", "run", "jog", "walk", "hike", "bike", "cycl", "swim", "sport", "football", "soccer", "basketball", "tennis", "dance", "skate"]),
        ("calm", ["meditat", "breath", "yoga", "pray", "calm", "mindful", "stretch"]),
        ("art", ["draw", "paint", "art", "sketch", "craft", "design"]),
        ("write", ["write", "writing", "journal", "diary", "poem", "blog"]),
        ("tidy", ["tidy", "clean", "room", "chore", "dish", "laundry", "bed", "vacuum", "wash"]),
    ]

    public static func forName(_ name: String) -> String {
        // The name in lower case, cut wherever a character is not a to z, a digit or a hyphen.
        var words: [String] = []
        var word = String.UnicodeScalarView()
        for scalar in name.lowercased().unicodeScalars {
            if ("a"..."z").contains(scalar) || ("0"..."9").contains(scalar) || scalar == "-" {
                word.append(scalar)
            } else if !word.isEmpty {
                words.append(String(word))
                word = String.UnicodeScalarView()
            }
        }
        if !word.isEmpty { words.append(String(word)) }
        return rules.first { _, keys in words.contains { w in keys.contains { w.hasPrefix($0) } } }?.0 ?? fallback
    }
}
