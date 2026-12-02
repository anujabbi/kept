import CoreGraphics
import Foundation
import ImageIO
import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// Lock states shaped like `A3-Lock`: Bloom (the sweater), a 12 day streak, the design's habits.
enum LockFixtures {
    /// A Wednesday, as in the Home fixtures.
    static let today = LocalDate(2026, 11, 25)

    /// Today's give-up time in these fixtures: a tick or a session before it is in time.
    static let due = 1_000

    private static let specs: [(title: String, target: Int, unit: String, photo: Bool)] = [
        ("Exercise", 30, "min", false),
        ("Read", 10, "pages", false),
        ("Practice guitar", 20, "min", false),
        ("Study", 45, "min", false),
        ("Tidy room", 1, "", true),
        ("Drink water", 8, "glasses", false),
        ("Stretch", 10, "min", false),
        ("Journal", 1, "", false),
        ("Meditate", 10, "min", false),
        ("Walk the dog", 20, "min", false),
    ]

    /// `total` habits, the first `done` ticked; the first `late` of those ticked after the give-up time.
    static func habits(_ total: Int, _ done: Int, late: Int = 0) -> TodaySummary {
        TodaySummary(habits: specs.prefix(total).enumerated().map { i, sp in
            let id = i + 1
            let entry = i < done
                ? HabitEntryEntity(habitId: id, date: today.description, progressValue: sp.target, completedAt: i < late ? due + 1 : due - 1)
                : nil
            return HabitToday(
                habit: HabitEntity(id: id, title: sp.title, iconKey: "run", proofType: sp.photo ? .photo : .manual, targetValue: sp.target, unit: sp.unit, createdAt: 0),
                entry: entry,
                dueMillis: due
            )
        })
    }

    /// `total` habits, the first `done` ticked, the first `late` of those after the give-up time.
    /// With everything done the lock is no longer active, as `LockPolicy` says, so the state is
    /// the open one.
    static func state(_ total: Int, _ done: Int, late: Int = 0) -> LockUi {
        let locked = done < total
        return LockUi(
            loaded: true,
            lock: LockState(
                settings: Settings(onboardingDone: true), today: habits(total, done, late: late), breakActiveUntil: nil, breaksUsedThisWeek: 0,
                userExceptions: [], unprotectedToday: false
            ),
            sprig: SprigState(level: 4, streakDays: 12, bestStreak: 12),
            lockActive: locked,
            blockedStillLocked: locked
        )
    }
}

/// Every state where Sprig stands highest or lowest, and where the text is longest.
let lockStates = [(1, 0), (1, 1), (2, 0), (2, 1), (2, 2), (10, 0), (10, 2), (10, 9), (10, 10)]

/// Lock states for night lockdown (issue #164): the design's Sprig, night holding the phone.
enum NightLockFixtures {
    /// `total` habits with `done` ticked; night lockdown holds either way, until `untilMinute`.
    static func state(_ total: Int = 2, _ done: Int = 2, untilMinute: Int = 7 * 60) -> LockUi {
        var state = LockFixtures.state(total, done)
        state.lock?.settings.nightLockEnabled = true
        state.lock?.settings.nightUntilMinute = untilMinute
        state.lockActive = true
        state.blockedStillLocked = true
        state.reason = .night
        return state
    }
}

/// Lock states with weekly goals (issue #165, story #175), on the week of Sunday 22 November 2026
/// with the goal "Exercise, 4 days a week" set long before, as in the issue's worked examples.
enum WeeklyLockFixtures {
    static let sunday = LocalDate(2026, 11, 22)
    static let wednesday = sunday.plusDays(3)
    private static let longAgo = LocalDate(2026, 11, 1)

    /// A goal's week as of `today`, with a session on each of `sessions` (0 = Sunday … 6 = Saturday).
    static func goal(_ id: Int, _ title: String, _ daysPerWeek: Int, _ today: LocalDate, _ sessions: Int..., target: (Int, String)? = nil) -> WeeklyGoalWeek {
        WeeklyGoalWeek(
            goal: WeeklyGoalEntity(
                id: id, title: title, iconKey: "run", daysPerWeek: daysPerWeek, createdAt: 0, effectiveFrom: longAgo.description,
                targetValue: target?.0, unit: target?.1
            ),
            week: WeeklyGoalRules.week(
                goal: WeeklyGoalRules.Goal(daysPerWeek: daysPerWeek, effectiveFrom: longAgo), sessionDates: Set(sessions.map { sunday.plusDays($0) }), today: today
            )
        )
    }

    /// `habitsTotal` habits with `habitsDone` ticked, and `goals`. The daily lock holds while a
    /// habit or a must-do session is left, as `LockPolicy` says inside the window.
    static func state(_ habitsTotal: Int, _ habitsDone: Int, _ goals: WeeklyGoalWeek...) -> LockUi {
        var state = LockFixtures.state(habitsTotal, habitsDone)
        state.lock?.weekly = goals
        let locked = state.lock.map { $0.habitsIncomplete || $0.weeklyMustDoIncomplete } ?? false
        state.lockActive = locked
        state.blockedStillLocked = locked
        state.reason = locked ? .daily : nil
        return state
    }

    /// Example A: Wednesday, nothing logged, both habits done.
    static func nothingDone() -> LockUi { state(2, 2, goal(1, "Exercise", 4, wednesday)) }

    /// Example C: Thursday after Wednesday's session.
    static func someDone() -> LockUi { state(2, 2, goal(1, "Exercise", 4, sunday.plusDays(4), 3)) }

    /// Example C: Friday, Thursday skipped, so 4 is out of reach.
    static func cantHit() -> LockUi { state(2, 2, goal(1, "Exercise", 4, sunday.plusDays(5), 3)) }

    /// A Saturday with one to go.
    static func saturday() -> LockUi { state(2, 2, goal(1, "Exercise", 4, sunday.plusDays(6), 0, 1, 2)) }

    /// A daily habit ("Read") and a must-do session both undone. The goal is "Swim", so its row is not taken for the habit "Exercise".
    static func combined() -> LockUi { state(2, 1, goal(1, "Swim", 4, wednesday)) }

    /// The longest activity a goal can have (28 characters).
    static func longName() -> LockUi { state(2, 2, goal(1, "Practice the piano every day", 4, wednesday)) }
}

/// Break states shaped like `A4-Break`: Bloom (the sweater), a 12 day streak, level 4.
enum BreakFixtures {
    /// `breaksUsed` this week before this one; 3 makes this the fourth, the last resort.
    static func state(breaksUsed: Int = 0, streak: Int = 12, level: Int = 4, breakMinutes: Int = 30) -> LockUi {
        LockUi(
            loaded: true,
            lock: LockState(
                settings: Settings(onboardingDone: true, breakDurationMin: breakMinutes), today: LockFixtures.habits(2, 0),
                breakActiveUntil: nil, breaksUsedThisWeek: breaksUsed, userExceptions: [], unprotectedToday: false
            ),
            sprig: SprigState(level: level, streakDays: streak, bestStreak: streak),
            lockActive: true,
            blockedStillLocked: true
        )
    }

    static let normal = state()
    static let lastResort = state(breaksUsed: 3)
}

/// A render of a lock or break page held beside the Android golden of the same name.
@MainActor
enum LockShots {
    struct Result {
        let golden: GoldenPixels
        let mine: GoldenPixels
        /// The share of pixels clearly apart.
        let share: Double
    }

    /// A PNG `Shot.page` wrote.
    static func image(_ name: String) throws -> CGImage {
        let source = try #require(CGImageSourceCreateWithURL(Render.directory.appendingPathComponent("\(name).png") as CFURL, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    /// Draws `content` at the size of the golden `name` and at its font scale (read from the
    /// name), writes `<prefix>_<name>.png` and a side-by-side sheet, and says how far apart they
    /// are. `ignoring` are rectangles, in points, left out of the count: what the iPhone design
    /// leaves out or says differently.
    static func against(_ name: String, prefix: String = "ios", ignoring: [CGRect] = [], @ViewBuilder content: () -> some View) throws -> Result {
        let golden = try #require(Goldens.golden(name), "missing golden \(name)")
        let fontScale: Double = name.hasSuffix("font2.0") ? 2 : 1
        let out = "\(prefix)_\(name)"
        try Shot.page(out, fontScale: fontScale, width: Double(golden.width) / Shot.scale, height: Double(golden.height) / Shot.scale, content: content)
        let mine = try image(out)
        try #require(mine.width == golden.width && mine.height == golden.height, "\(name) is \(mine.width) × \(mine.height), the golden \(golden.width) × \(golden.height)")
        let theirs = try #require(GoldenPixels(golden))
        let ours = try #require(GoldenPixels(mine))
        let difference = try #require(ours.difference(from: theirs))
        let share = share(theirs, ours, ignoring: ignoring)
        let row = Comparison(name: name, android: golden, ios: mine, map: difference.map.image, share: share)
        try Render.png(ComparisonRow(comparison: row, width: 412).padding(12).background(DaybreakColors.cream), width: 3 * 420 + 24, scale: 1.5, name: "\(out)-vs-android")
        return Result(golden: theirs, mine: ours, share: share)
    }

    /// The share of pixels more than 40 of 255 apart in any channel, outside `ignoring` (in points).
    static func share(_ a: GoldenPixels, _ b: GoldenPixels, ignoring: [CGRect] = [], rows: Range<Double>? = nil) -> Double {
        let skip = ignoring.map { CGRect(x: $0.minX * Shot.scale, y: $0.minY * Shot.scale, width: $0.width * Shot.scale, height: $0.height * Shot.scale) }
        let top = rows.map { max(0, Int($0.lowerBound * Shot.scale)) } ?? 0
        let bottom = rows.map { min(a.height, Int($0.upperBound * Shot.scale)) } ?? a.height
        var apart = 0
        var counted = 0
        for y in top..<bottom {
            for x in 0..<a.width {
                if skip.contains(where: { $0.contains(CGPoint(x: x, y: y)) }) { continue }
                counted += 1
                if b.distance(x, y, from: a.colour(x, y)) > 40 { apart += 1 }
            }
        }
        return counted == 0 ? 0 : Double(apart) / Double(counted)
    }

    /// Android's "Phone" button: the left half of the footer row, which the iPhone screen leaves empty.
    static func phoneButton(width: Double = 412, height: Double = 915, fontScale: Double = 1) -> CGRect {
        CGRect(x: 0, y: height - (fontScale > 1 ? 80 : 50) - 28 - 12, width: width / 2 + 6, height: (fontScale > 1 ? 80 : 50) + 30)
    }
}

/// A rectangle in points, with Compose's `overlaps`.
struct Box: CustomStringConvertible {
    var left: Double, top: Double, right: Double, bottom: Double

    var width: Double { right - left }
    var height: Double { bottom - top }
    func overlaps(_ o: Box) -> Bool { left < o.right && o.left < right && top < o.bottom && o.top < bottom }
    var description: String { "(\(left), \(top), \(right), \(bottom))" }
}

/// The hill's top edge at `x` for a crest at `crest` on a screen `width` wide.
func hillAt(_ x: Double, crest: Double, width: Double) -> Double {
    let a = width / 2 + 60
    let k = min(max((x - width / 2) / a, -1), 1)
    return crest + 48 - 48 * (1 - k * k).squareRoot()
}

/// True when no word of `text` is wider than `width` in `style`: a line can then only end between words.
func noWordSplit(_ text: String, _ style: KeptTextStyle, width: Double, fontScale: Double) -> Bool {
    text.split(separator: " ").allSatisfy { style.width(text: String($0), fontScale: fontScale) <= width + 0.01 }
}

/// Where the lock screen's sky puts its parts on a screen of `size`, worked out as the view works
/// it out (`LockFrame`), for the checks the Android tests make on the laid-out screen.
@MainActor
struct LockGeometry {
    let face: LockFace
    let frame: LockFrame
    let size: CGSize
    let fontScale: Double

    init(_ state: LockUi, size: CGSize, fontScale: Double) {
        face = LockFace.of(state)
        frame = LockFrame.of(face: face, width: size.width, inset: 0, fontScale: fontScale, displayScale: Shot.scale)
        self.size = size
        self.fontScale = fontScale
    }

    var crest: Double { Double(frame.crestDp) }

    var sprig: Box? {
        guard frame.showSprig else { return nil }
        let right = size.width - Double(HomeSprig.compactSprigEndDp)
        return Box(left: right - Double(frame.sprigDp), top: frame.sprigTop, right: right, bottom: frame.sprigTop + Double(frame.sprigDp))
    }

    private var grid: LockPixelGrid { LockPixelGrid(fontScale: fontScale, displayScale: Shot.scale) }

    /// The chip over the weekly headline, or nil on the other faces.
    var chip: Box? {
        guard face.weekly else { return nil }
        let height = Double(WeeklyChip.heightPx(grid)) / Shot.scale
        let words = DaybreakType.caption.copy(fontWeight: .bold).width(text: WeeklyLockCopy.chip, fontScale: fontScale)
        let width = 12 + FontScaling.points(sp: 13, fontScale: fontScale) + 6 + words + 12
        return Box(left: 24, top: frame.textTop, right: 24 + width, bottom: frame.textTop + height)
    }

    var headline: Box {
        let top = chip.map { $0.bottom + 16 } ?? frame.textTop
        let measured = frame.headlineStyle.measure(text: face.shownHeadline, width: frame.textWidth, fontScale: fontScale)
        return Box(left: 24, top: top, right: 24 + measured.width, bottom: top + grid.textHeight(face.shownHeadline, frame.headlineStyle, width: frame.textWidth))
    }

    var headlineLines: Int {
        let style = frame.headlineStyle
        let one = style.measure(text: "Ag", width: nil, fontScale: fontScale).height
        let all = style.measure(text: face.shownHeadline, width: frame.textWidth, fontScale: fontScale).height
        return Int(((all - one) / style.scaledLineHeight(fontScale: fontScale)).rounded()) + 1
    }

    var line: Box {
        let top = headline.bottom + (face.weekly ? 10 : 8)
        let measured = LockFace.lineStyle.measure(text: face.line, width: frame.textWidth, fontScale: fontScale)
        return Box(left: 24, top: top, right: 24 + measured.width, bottom: top + grid.textHeight(face.line, LockFace.lineStyle, width: frame.textWidth))
    }

    /// The checks every face shares: no word of the headline or the line is split; Sprig's box
    /// touches neither; both stay on the screen; the block ends above the crest; Sprig's top is
    /// above the crest and its bottom below the hill at both lower corners.
    func expectFits(_ at: String) {
        #expect(noWordSplit(face.shownHeadline, frame.headlineStyle, width: frame.textWidth, fontScale: fontScale), "\(at): the headline splits a word")
        #expect(noWordSplit(face.line, LockFace.lineStyle, width: frame.textWidth, fontScale: fontScale), "\(at): the line splits a word")
        for (tag, text) in [("lock_headline", headline), ("lock_line", line)] {
            if let sprig { #expect(!sprig.overlaps(text), "\(at): Sprig \(sprig) overlaps \(tag) \(text)") }
            #expect(text.left >= 0 && text.right <= size.width, "\(at): \(tag) \(text) runs off the screen")
        }
        #expect(line.bottom <= crest + 0.5, "\(at): the headline block ends below the crest (\(line.bottom) > \(crest))")
        if let sprig {
            for x in [sprig.left, sprig.right] {
                #expect(sprig.bottom >= hillAt(x, crest: crest, width: size.width) + 1, "\(at): Sprig's bottom \(sprig.bottom) is not below the hill at x=\(x)")
            }
            #expect(sprig.top < crest, "\(at): Sprig's top \(sprig.top) is under the crest \(crest)")
        }
    }
}

/// The height a view takes at `width` when it is given all the height it asks for, in points.
@MainActor
func naturalHeight(_ name: String, width: Double, fontScale: Double = 1, @ViewBuilder _ content: () -> some View) throws -> Double {
    let pixels = try Shot.page("measure_\(name)", fontScale: fontScale, width: width, height: nil, content: content)
    return Double(pixels.height) / Shot.scale
}

/// The lock footer's height at `width`: the rule, 12 above the button row and 28 below it.
@MainActor
func lockFooterHeight(_ state: LockUi, width: Double, fontScale: Double) throws -> Double {
    try naturalHeight("lock_footer", width: width, fontScale: fontScale) {
        LockFooter(face: LockFace.of(state), rule: LockPalette.rule, fade: nil, actions: LockActions())
    }
}

/// `assertLockFits`: at font 1.0 and 2.0, in every `lockStates` state, the sky fits (`expectFits`)
/// and the footer's button is whole, on the screen and at least 48pt tall.
@MainActor
func expectLockFits(width: Double, height: Double) throws {
    for f in [1.0, 2.0] {
        for (total, done) in lockStates {
            let state = LockFixtures.state(total, done)
            let geometry = LockGeometry(state, size: CGSize(width: width, height: height), fontScale: f)
            let at = "\(done)/\(total) at \(f) on \(Int(width)) × \(Int(height))"
            geometry.expectFits(at)
            let footer = try lockFooterHeight(state, width: width, fontScale: f)
            // The button is the footer less its rule and its 12 and 28 of padding.
            #expect(footer - 1.5 - 40 >= 47.9, "\(at): the footer's button is \(footer - 41.5) tall")
            #expect(geometry.frame.skyHeight + footer <= height + 0.5, "\(at): the footer is pushed off the screen")
        }
    }
}
