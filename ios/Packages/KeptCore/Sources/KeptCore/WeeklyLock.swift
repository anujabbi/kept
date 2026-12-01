// Port of core/domain/WeeklyLock.kt.

// Weekly goals on the lock path (issue #165, story #175): the weekly lock screen's words, the
// must-do notification, the lock notification's count, what Home counts, and the confirm for
// loosening a goal that holds the lock. All of it pure, so the screens and the lock only draw and
// post what is decided here.

/// The weekly lock screen's copy (issue #165, Lock screen; mockup 3). Final; do not reword here.
public enum WeeklyLockCopy {
    public static let nbsp: Character = WeeklyGoalCopy.nbsp

    public static let chip = "Weekly goal"
    public static let section = WeeklyCardCopy.section
    public static let today: String = WeeklyCardCopy.todayRow
    public static let hint = "Skip today and tomorrow locks too."

    /// The detail on a weekly session's row in the habits list, when habits hold the lock too.
    public static let rowDetail = "This week"

    /// `rowDetail` with the goal's target beside it: "This week · 30 min"; as before with none (story #205).
    public static func rowDetail(_ target: String?) -> String {
        guard let target else { return rowDetail }
        return "\(rowDetail) · \(target)"
    }

    public static let legendDone = "Done"
    public static let legendSkipped = "Skipped"
    public static let legendToday = "Today"
    public static let legendComingUp = "Coming up"

    /// "1 day", "4 days".
    public static func days(_ n: Int) -> String { n == 1 ? "1 day" : "\(n) days" }

    /// "4 days left, 4 to go."; on a Saturday "1 day left, 1 to go."
    public static func headline(remaining: Int, needed: Int) -> String { "\(days(remaining)) left, \(needed) to go." }

    /// The line under the headline. Once the week's target is out of reach it says so, and that
    /// today still counts; otherwise how far the week is and what unlocks.
    public static func line(activity: String, done: Int, target: Int, canStillHitTarget: Bool) -> String {
        if !canStillHitTarget { return "You can't hit \(target) this week, but today still counts." }
        if done == 0 { return "No \(inSentence(activity)) yet this week. Do today's session to unlock." }
        return "\(done) of \(target) done. Do today's session to unlock."
    }

    /// Beside "This week": "Exercise · 0 of 4". The count stays on one line.
    public static func summary(activity: String, done: Int, target: Int) -> String {
        "\(activity) · \(done)\(nbsp)of\(nbsp)\(target)"
    }

    public static func markDone(_ activity: String) -> String { "Mark today's \(inSentence(activity)) done" }

    /// An activity as it reads inside a sentence: "Exercise" becomes "exercise", "Tidy room"
    /// "tidy room". Only the first letter is lowered, and not when the next one is a capital too,
    /// so "TV-free night" and "Read Dune" keep theirs.
    public static func inSentence(_ activity: String) -> String {
        let a = KotlinText.trim(activity)
        if a.isEmpty || KotlinText.secondCharIsUpperCase(a) { return a }
        return KotlinText.lowercaseFirstChar(a)
    }
}

/// Everything the weekly lock screen shows for the goal holding the lock, worked out from its
/// `WeeklyGoalRules.Week` so the screen only draws it.
public struct WeeklyLockScreen: Equatable, Sendable {
    public var headline: String
    public var line: String
    public var summary: String
    /// Sunday to Saturday.
    public var days: [WeeklyCardDay]
    /// The today row's title: the activity as the person wrote it.
    public var activity: String
    /// The today row's detail: "Today · 30 min", or "Today" for a goal with no target.
    public var todayDetail: String
    /// "Skip today and tomorrow locks too.", or nil on the one day it would be untrue.
    public var hint: String?
    public var button: String

    public init(
        headline: String,
        line: String,
        summary: String,
        days: [WeeklyCardDay],
        activity: String,
        todayDetail: String,
        hint: String?,
        button: String
    ) {
        self.headline = headline
        self.line = line
        self.summary = summary
        self.days = days
        self.activity = activity
        self.todayDetail = todayDetail
        self.hint = hint
        self.button = button
    }

    /// `daysPerWeek` is the goal's full target, which decides the hint on a Saturday: tomorrow
    /// is a new week, and only a 7-day goal locks on its Sunday. `goalTarget` is the goal's
    /// target as `WeeklyGoalCopy.target` reads it, or nil.
    public static func of(activity: String, week: WeeklyGoalRules.Week, daysPerWeek: Int, goalTarget: String? = nil) -> WeeklyLockScreen {
        WeeklyLockScreen(
            headline: WeeklyLockCopy.headline(remaining: week.remaining, needed: week.needed),
            line: WeeklyLockCopy.line(activity: activity, done: week.done, target: week.target, canStillHitTarget: week.canStillHitTarget),
            summary: WeeklyLockCopy.summary(activity: activity, done: week.done, target: week.target),
            days: week.days.map(WeeklyCardDay.of),
            activity: activity,
            todayDetail: WeeklyCardCopy.todayRow(goalTarget),
            hint: week.remaining > 1 || daysPerWeek >= WeeklyGoalRules.maxDays ? WeeklyLockCopy.hint : nil,
            button: WeeklyLockCopy.markDone(activity)
        )
    }
}

/// Which of its faces the lock screen shows (issue #165, "One lock, many reasons").
public enum LockScreenKind: CaseIterable, Sendable {
    /// Night lockdown holds: its own screen, whatever else is undone (issue #164).
    case night

    /// The habits list, with a "This week" row for each must-do session, and the gold open state.
    case habits

    /// Only a weekly goal's must-do session holds the lock: the weekly variant.
    case weekly

    public static func of(night: Bool, habitsIncomplete: Bool, weeklyMustDoIncomplete: Bool) -> LockScreenKind {
        if night { return .night }
        if weeklyMustDoIncomplete && !habitsIncomplete { return .weekly }
        return .habits
    }
}

/// The must-do sessions that stand between the person and open apps today, as Home, the lock
/// notification and the "Promise kept" moment count them. A must-do day's session counts from the
/// morning until the give-up time; after it the lock is over for the day, so nothing is left to
/// wait for (`pastDue`).
public enum WeeklyHold {
    public static func left(weeks: [WeeklyGoalRules.Week], pastDue: Bool) -> Int {
        pastDue ? 0 : weeks.filter(\.isMustDay).count
    }

    /// Every must-do session of today is logged, and before the give-up time (story #176): the
    /// weekly half of "today's promise is kept". `loggedAt` has one entry for each goal whose
    /// today counts: when its session was logged (epoch millis), or nil. True with none.
    public static func allInTime(loggedAt: [Int?], dueMillis: Int) -> Bool {
        loggedAt.allSatisfy { at in
            guard let at else { return false }
            return at < dueMillis
        }
    }

    /// Must-do sessions today has lost (story #176): after the give-up time, each one not logged
    /// before it. Until then nothing is lost; a session still to do is `left`.
    public static func missed(loggedAt: [Int?], pastDue: Bool, dueMillis: Int) -> Int {
        guard pastDue else { return 0 }
        return loggedAt.filter { at in
            guard let at else { return true }
            return at >= dueMillis
        }.count
    }
}

/// What Home's sky, headline and Sprig count: the daily habits plus each must-do session still
/// holding (`WeeklyHold.left`). With none, it is the habits alone, as before weekly goals.
///
/// A must-do session not logged before the give-up time (`WeeklyHold.missed`) stops holding, but
/// the day is missed (story #176): `keptOnTime` is false and `weeklyMissed` says why.
public struct HomeDay: Equatable, Sendable {
    public var total: Int
    public var done: Int
    public var keptOnTime: Bool
    public var weeklyMissed: Bool

    public init(total: Int, done: Int, keptOnTime: Bool, weeklyMissed: Bool = false) {
        self.total = total
        self.done = done
        self.keptOnTime = keptOnTime
        self.weeklyMissed = weeklyMissed
    }

    public static func of(habitsTotal: Int, habitsDone: Int, habitsAllDoneOnTime: Bool, weeklyLeft: Int, weeklyMissed: Int = 0) -> HomeDay {
        HomeDay(
            total: habitsTotal + weeklyLeft,
            done: habitsDone,
            keptOnTime: habitsAllDoneOnTime && weeklyLeft == 0 && weeklyMissed == 0,
            weeklyMissed: weeklyMissed > 0
        )
    }
}

/// The must-do notification (issue #165, The mechanic): once per goal per day, at the lock start
/// or as soon as the must-do state appears later in the window.
public enum MustDoNotice {
    /// "No exercise yet this week", or "1 of 4 exercise so far this week" once a session is logged.
    public static func title(activity: String, done: Int, target: Int) -> String {
        let a = WeeklyLockCopy.inSentence(activity)
        return done == 0 ? "No \(a) yet this week" : "\(done) of \(target) \(a) so far this week"
    }

    public static func body(remaining: Int, needed: Int) -> String {
        "Only \(WeeklyLockCopy.days(remaining)) left and you need \(needed). Your apps are locked until today's session is done."
    }

    public struct Goal: Equatable, Sendable {
        public var id: Int
        public var activity: String
        public var week: WeeklyGoalRules.Week

        public init(id: Int, activity: String, week: WeeklyGoalRules.Week) {
            self.id = id
            self.activity = activity
            self.week = week
        }
    }

    /// `date` is the day the notification is for: what gets stored as the goal's once-a-day mark.
    public struct Post: Equatable, Sendable {
        public var goalId: Int
        public var date: String
        public var title: String
        public var body: String

        public init(goalId: Int, date: String, title: String, body: String) {
            self.goalId = goalId
            self.date = date
            self.title = title
            self.body = body
        }
    }

    public struct Decision: Equatable, Sendable {
        public var post: [Post]
        public var clear: [Int]

        public init(post: [Post], clear: [Int]) {
            self.post = post
            self.clear = clear
        }

        public var nothing: Bool { post.isEmpty && clear.isEmpty }
    }

    /// What to post and what to take down right now.
    ///
    /// A goal is posted when today is its must-do day, the lock window is open (`windowActive`),
    /// and it has not been posted today: `notified` is the stored mark, goal id to ISO date, and
    /// it is what keeps the notification to once a day across an undo, an edit and a restart of
    /// the process. A break does not hold it back: the lock it explains comes back when the break
    /// ends.
    ///
    /// A notification already showing (`showing`, goal ids) comes down once what it says is
    /// no longer true: the session is logged, the goal is changed or removed, or the give-up time
    /// has ended the lock. It does not come back that day.
    public static func decide(
        onboardingDone: Bool,
        windowActive: Bool,
        goals: [Goal],
        notified: [Int: String],
        showing: Set<Int>
    ) -> Decision {
        let locking = onboardingDone && windowActive ? goals.filter(\.week.isMustDay) : []
        let post = locking.filter { notified[$0.id] != $0.week.today.description }.map {
            Post(
                goalId: $0.id,
                date: $0.week.today.description,
                title: title(activity: $0.activity, done: $0.week.done, target: $0.week.target),
                body: body(remaining: $0.week.remaining, needed: $0.week.needed)
            )
        }
        let lockingIds = Set(locking.map(\.id))
        return Decision(post: post, clear: showing.filter { !lockingIds.contains($0) }.sorted())
    }
}

/// The lock's own notification (issue #165: it counts must-do sessions with the habits).
public enum LockNotice {
    public struct Input: Equatable, Sendable {
        public var onboardingDone: Bool
        /// Night lockdown would hold right now, break or no break.
        public var night: Bool
        public var nightUntilMinute: Int
        /// When the running break ends, as a label ("3:30 pm"), or nil when there is none.
        public var breakUntil: String?
        public var habitsTotal: Int
        public var habitsLeft: Int
        public var allDoneOnTime: Bool
        /// Must-do sessions still holding today (`WeeklyHold.left`).
        public var weeklyLeft: Int
        /// Must-do sessions not logged before the give-up time (`WeeklyHold.missed`).
        public var weeklyMissed: Int
        public var dailyLockActive: Bool
        public var lockFromMinute: Int
        public var dueMinute: Int

        public init(
            onboardingDone: Bool,
            night: Bool,
            nightUntilMinute: Int,
            breakUntil: String?,
            habitsTotal: Int,
            habitsLeft: Int,
            allDoneOnTime: Bool,
            weeklyLeft: Int,
            weeklyMissed: Int = 0,
            dailyLockActive: Bool,
            lockFromMinute: Int,
            dueMinute: Int
        ) {
            self.onboardingDone = onboardingDone
            self.night = night
            self.nightUntilMinute = nightUntilMinute
            self.breakUntil = breakUntil
            self.habitsTotal = habitsTotal
            self.habitsLeft = habitsLeft
            self.allDoneOnTime = allDoneOnTime
            self.weeklyLeft = weeklyLeft
            self.weeklyMissed = weeklyMissed
            self.dailyLockActive = dailyLockActive
            self.lockFromMinute = lockFromMinute
            self.dueMinute = dueMinute
        }
    }

    /// "1 habit and 1 weekly session left today", or either half alone.
    public static func left(habits: Int, weekly: Int) -> String {
        var parts: [String] = []
        if habits > 0 || weekly == 0 { parts.append("\(habits) habit\(habits == 1 ? "" : "s")") }
        if weekly > 0 { parts.append("\(weekly) weekly session\(weekly == 1 ? "" : "s")") }
        return parts.joined(separator: " and ") + " left today"
    }

    /// Habits done in time, a must-do session not: "Promise kept." would be untrue (DECISIONS.md, #176).
    public static let weeklyMissed = "A weekly session wasn't logged in time, so today is missed."

    /// Title and text. Night lockdown is asked first: it holds whatever the day's promise says.
    public static func of(_ i: Input) -> (String, String) {
        if !i.onboardingDone { return ("KEPT", "Finish setup to start locking") }
        if i.night, let breakUntil = i.breakUntil { return ("Lock paused", "Apps re-lock at \(breakUntil)") }
        if i.night { return (NightNotice.title, NightNotice.text(i.nightUntilMinute)) }
        if i.weeklyLeft == 0 && i.habitsTotal == 0 { return ("KEPT", "No habits set for today") }
        if i.weeklyLeft == 0 && i.allDoneOnTime && i.weeklyMissed == 0 { return ("All habits done", "Apps are open. Promise kept.") }
        if i.weeklyLeft == 0 && i.allDoneOnTime { return ("All habits done", weeklyMissed) }
        if i.weeklyLeft == 0 && i.habitsLeft == 0 { return ("All habits done", "Ticked after the give-up time, so today is missed.") }
        if let breakUntil = i.breakUntil { return ("Lock paused", "Apps re-lock at \(breakUntil)") }
        if i.dailyLockActive {
            return (left(habits: i.habitsLeft, weekly: i.weeklyLeft), "Apps locked until \(i.dueMinute.minuteOfDayLabel())")
        }
        return (left(habits: i.habitsLeft, weekly: i.weeklyLeft), "Apps lock at \(i.lockFromMinute.minuteOfDayLabel())")
    }
}

/// Changing a weekly goal that is holding the lock (issue #165, Edge cases). Lowering its days a
/// week or deleting it can open the apps early, so it asks first through the lock-change confirm;
/// raising it or renaming it opens nothing and applies at once.
public enum WeeklyGoalLockEdit {
    public static let lowerWhileLocked = "Your apps are locked right now. Lowering this goal can open them early. Still lower it?"
    public static let deleteWhileLocked = "Your apps are locked right now. Deleting this goal can open them early. Still delete it?"

    /// A goal holds the lock when today is its must-do day and the daily lock is in force.
    public static func holdsLock(dailyLockActive: Bool, week: WeeklyGoalRules.Week) -> Bool { dailyLockActive && week.isMustDay }

    /// What a save from `savedDays` to `newDays` a week asks while the goal holds the lock; nil asks nothing.
    public static func saveConfirm(savedDays: Int, newDays: Int) -> String? { newDays < savedDays ? lowerWhileLocked : nil }

    /// What a save or a delete asks first; nil when it applies at once.
    public static func confirm(holdsLock: Bool, savedDays: Int, newDays: Int?) -> String? {
        if !holdsLock { return nil }
        guard let newDays else { return deleteWhileLocked }
        return saveConfirm(savedDays: savedDays, newDays: newDays)
    }
}
