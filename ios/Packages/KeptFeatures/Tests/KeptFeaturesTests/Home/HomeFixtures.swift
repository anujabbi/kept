// Port of feature/home/HomeFixtures.kt.

import CoreGraphics
import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// Home states shaped like the design files: a Wednesday, a 12 day streak, Bloom.
enum HomeFixtures {
    /// A Wednesday, so the week row reads T F S S M T W like `Main`.
    static let today = LocalDate.of(2026, 11, 25)

    /// Today's give-up time in these fixtures: a tick or a session before it is in time.
    static let due = 1_000

    private struct Spec {
        var title: String
        var target: Int
        var unit: String
        var photo = false
    }

    private static let specs = [
        Spec(title: "Exercise", target: 30, unit: "min"),
        Spec(title: "Read", target: 10, unit: "pages"),
        Spec(title: "Practice guitar", target: 20, unit: "min"),
        Spec(title: "Study", target: 45, unit: "min"),
        Spec(title: "Tidy room", target: 1, unit: "", photo: true),
        Spec(title: "Drink water", target: 8, unit: "glasses"),
        Spec(title: "Stretch", target: 10, unit: "min"),
        Spec(title: "Journal", target: 1, unit: ""),
        Spec(title: "Meditate", target: 10, unit: "min"),
        Spec(title: "Walk the dog", target: 20, unit: "min"),
    ]

    /// `total` habits, the first `done` ticked; the first `late` of those ticked after the give-up time.
    static func habits(total: Int, done: Int, late: Int = 0) -> TodaySummary {
        TodaySummary(
            habits: specs.prefix(total).enumerated().map { i, sp in
                let id = i + 1
                let entry: HabitEntryEntity? = i < done
                    ? HabitEntryEntity(habitId: id, date: today.description, progressValue: sp.target, completedAt: i < late ? due + 1 : due - 1)
                    : nil
                return HabitToday(
                    habit: HabitEntity(id: id, title: sp.title, iconKey: "run", proofType: sp.photo ? .photo : .manual, targetValue: sp.target, unit: sp.unit, createdAt: 0),
                    entry: entry,
                    dueMillis: due
                )
            }
        )
    }

    /// `Main`'s week: kept, shielded, kept × 4, then today.
    private static func lastSeven() -> [(LocalDate, DayRecordEntity?)] {
        stride(from: 6, through: 0, by: -1).map { back in
            let d = today.minusDays(back)
            let r: DayRecordEntity? = switch back {
            case 0: nil
            case 5: DayRecordEntity(date: d.description, shieldConsumed: true, finalized: true)
            default: DayRecordEntity(date: d.description, countedForStreak: true, finalized: true)
            }
            return (d, r)
        }
    }

    static func state(
        total: Int,
        done: Int,
        late: Int = 0,
        pastDue: Bool = false,
        lockOff: Bool = false,
        firstLanding: Bool = false,
        shieldReady: Bool = true,
        week: [(LocalDate, DayRecordEntity?)] = lastSeven(),
        weekly: [WeeklyGoalWeek] = []
    ) -> HomeUiState {
        let t = habits(total: total, done: done, late: late)
        return HomeUiState(
            loaded: true,
            today: t,
            sprig: SprigState(level: 4, streakDays: 12, bestStreak: 12, shieldAvailable: shieldReady),
            lock: LockState(settings: KeptData.Settings(), today: t, breakActiveUntil: nil, breaksUsedThisWeek: 0, userExceptions: [], unprotectedToday: false),
            pastDue: pastDue,
            dueMillis: due,
            date: today,
            // Android's fixture misses usage access; an iPhone's lock needs Screen Time.
            missingLockPermissions: lockOff ? [.screenTime] : [],
            lastSeven: week,
            firstLanding: firstLanding,
            weeklyGoals: weekly
        )
    }

    /// The Sunday of `today`'s week: 22 November 2026.
    static let sunday = WeeklyGoalRules.weekStart(today)

    /// A weekly goal's week as `on` (Wednesday unless said), with a session on each of `sessions`,
    /// counted as days after Sunday (0 = Sunday). Set long ago unless `from` says when.
    static func goal(
        _ id: Int,
        _ title: String,
        _ daysPerWeek: Int,
        _ sessions: Int...,
        on: LocalDate = today,
        from: LocalDate = LocalDate.of(2026, 11, 1),
        target: (Int, String)? = nil
    ) -> WeeklyGoalWeek {
        let start = WeeklyGoalRules.weekStart(on)
        let dates = Set(sessions.map { start.plusDays($0) })
        return WeeklyGoalWeek(
            goal: WeeklyGoalEntity(
                id: id, title: title, iconKey: "run", daysPerWeek: daysPerWeek, createdAt: 0, effectiveFrom: from.description,
                targetValue: target?.0, unit: target?.1
            ),
            week: WeeklyGoalRules.week(goal: WeeklyGoalRules.Goal(daysPerWeek: daysPerWeek, effectiveFrom: from), sessionDates: dates, today: on),
            // A session logged today was logged in time, unless a test says otherwise.
            loggedTodayAt: dates.contains(on) ? due - 1 : nil
        )
    }

    /// Wednesday, sessions on Sunday and Tuesday, 4 a week: on track, with a skipped Monday.
    static func onTrack() -> WeeklyGoalWeek { goal(1, "Exercise", 4, 0, 2) }

    /// Worked example A: 4 a week, nothing logged, Wednesday.
    static func todayCounts() -> WeeklyGoalWeek { goal(1, "Exercise", 4) }

    /// 3 a week, done on Sunday, Monday and today.
    static func completeWeek() -> WeeklyGoalWeek { goal(1, "Exercise", 3, 0, 1, 3) }

    /// Worked example B: 4 a week, one session on Sunday, the clock on Monday.
    static func exampleB() -> WeeklyGoalWeek { goal(1, "Exercise", 4, 0, on: sunday.plusDays(1)) }

    /// Three goals, the limit: on track, today counts, and one set this Tuesday.
    static func threeGoals() -> [WeeklyGoalWeek] {
        [
            onTrack(),
            goal(2, "Read", 5, 0),
            goal(3, "Practice", 2, from: sunday.plusDays(2)),
        ]
    }

    /// Every day kind once: missed, lock off, shielded, kept, kept, kept, today.
    static func everyDayKind() -> [(LocalDate, DayRecordEntity?)] {
        stride(from: 6, through: 0, by: -1).map { back in
            let d = today.minusDays(back)
            let r: DayRecordEntity? = switch back {
            case 6: DayRecordEntity(date: d.description, finalized: true)
            case 5: DayRecordEntity(date: d.description, unprotected: true, finalized: true)
            case 4: DayRecordEntity(date: d.description, shieldConsumed: true, finalized: true)
            case 0: nil
            default: DayRecordEntity(date: d.description, countedForStreak: true, finalized: true)
            }
            return (d, r)
        }
    }
}

/// Home as the app shows it: the page above the tab bar.
struct HomeFrame: View {
    let s: HomeUiState
    var actions = HomeActions()
    var shieldOpen = false

    var body: some View {
        VStack(spacing: 0) {
            HomeContent(s: s, actions: actions, shieldOpen: shieldOpen).frame(maxHeight: .infinity)
            KeptTabBar(selected: .today, onSelect: { _ in }).testTag("home_tab_bar")
        }
    }
}

/// The issue's Sprig states: 0/1, 0/3, 3/3, 0/6, 6/6, 0/10.
let sprigStates = [(1, 0), (3, 0), (3, 3), (6, 0), (6, 6), (10, 0)]

/// Every state where Sprig stands highest or lowest, both layouts.
let hillStates = sprigStates + [(1, 1), (2, 2), (4, 4), (9, 10), (10, 10), (4, 0), (2, 0)]

/// A screen the Android tests run at, in pixels at 420dpi: what Robolectric's `w412dp-h915dp`,
/// `w360dp-h640dp` and `w390dp-h844dp` come to. A layout that counts whole points sees 411, 359
/// and 389 of them, as it does on Android.
struct Screen: Sendable {
    let width: Int
    let height: Int

    static let phone = Screen(width: 1081, height: 2401)
    static let narrow = Screen(width: 945, height: 1680)
    static let mid = Screen(width: 1023, height: 2215)

    var widthPoints: Double { Double(width) / Goldens.density }
    var heightPoints: Double { Double(height) / Goldens.density }
}

/// Where the tagged views of a rendered screen are, in points from its top left corner.
@MainActor
final class Tags {
    private(set) var frames: [String: CGRect] = [:]

    /// The newest layout replaces what was known, so a view that has gone is gone here too.
    func record(_ anchors: [String: Anchor<CGRect>], _ geometry: GeometryProxy) {
        frames = anchors.mapValues { geometry[$0] }
    }

    /// Lays `content` out as a render test draws it, at `screen`'s size and the goldens' density,
    /// and returns where its tagged views came out. Nothing is written to disk.
    static func layout(fontScale: Double = 1, screen: Screen = .phone, reduceMotion: Bool = true, @ViewBuilder _ content: () -> some View) -> Tags {
        let tags = Tags()
        let view = KeptTheme(reduceMotion: reduceMotion) {
            content().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(DaybreakColors.cream).recording(tags)
        }
        .environment(\.keptFontScale, fontScale)
        .environment(\.keptStaticRender, true)
        .environment(\.displayScale, Goldens.density)
        .frame(width: screen.widthPoints, height: screen.heightPoints)
        .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: view)
        // The layout is what is wanted, so the picture is drawn small.
        renderer.scale = 0.25
        _ = renderer.cgImage
        return tags
    }

    func has(_ tag: String) -> Bool { frames[tag] != nil }

    func frame(_ tag: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> CGRect {
        try #require(frames[tag], "no view tagged \(tag)", sourceLocation: sourceLocation)
    }

    func top(_ tag: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> Double {
        try frame(tag, sourceLocation: sourceLocation).minY
    }

    func bottom(_ tag: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> Double {
        try frame(tag, sourceLocation: sourceLocation).maxY
    }
}

extension View {
    /// Records where every tagged view below is, each time the view is laid out.
    func recording(_ tags: Tags) -> some View {
        backgroundPreferenceValue(TestTagBounds.self) { anchors in
            GeometryReader { geometry in
                let _ = tags.record(anchors, geometry)
                Color.clear
            }
        }
    }
}

/// Home drawn as an Android screenshot test draws it, and where its tagged views came out.
@MainActor
struct HomeRender {
    let pixels: Pixels
    let tags: Tags
    let image: CGImage

    /// `scroll` moves the page up by that many points, as a scrolled screenshot shows it.
    static func draw(
        _ name: String, _ s: HomeUiState, fontScale: Double = 1, screen: Screen = .phone, scroll: Double = 0, shieldOpen: Bool = false
    ) throws -> HomeRender {
        let tags = Tags()
        let pixels = try Shot.page(name, fontScale: fontScale, width: screen.widthPoints, height: screen.heightPoints) {
            HomeFrame(s: s, shieldOpen: shieldOpen).environment(\.homeRenderScroll, scroll).recording(tags)
        }
        let source = try #require(CGImageSourceCreateWithURL(Render.directory.appendingPathComponent("\(name).png") as CFURL, nil))
        return HomeRender(pixels: pixels, tags: tags, image: try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)))
    }

}

extension Tags {
    /// Where Home's page scrolls: from 24pt above the sky's bottom edge down to the tab bar.
    func viewport(sourceLocation: SourceLocation = #_sourceLocation) throws -> (top: Double, bottom: Double) {
        (try top("home_crest", sourceLocation: sourceLocation) + Hill.rise - 24, try top("home_tab_bar", sourceLocation: sourceLocation))
    }

    /// How far Android's `performScrollTo` scrolls the page to bring the view tagged `tag` into
    /// view: the least that puts it inside the scroll area, and no further than the page goes.
    /// Read from a layout that is not scrolled.
    func scroll(to tag: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> Double {
        let viewport = try viewport(sourceLocation: sourceLocation)
        let target = try frame(tag, sourceLocation: sourceLocation)
        let a = target.minY - viewport.top
        let b = target.maxY - viewport.bottom
        let wanted = (a > 0) == (b > 0) && a != 0 && b != 0 ? (abs(a) < abs(b) ? a : b) : 0
        let furthest = max(0, try frame("home_page", sourceLocation: sourceLocation).height - (viewport.bottom - viewport.top))
        let scroll = min(max(wanted, 0), furthest)
        return (scroll * Goldens.density).rounded() / Goldens.density
    }

    /// True when the view tagged `tag` is wholly inside the page's scroll area.
    func isDisplayed(_ tag: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> Bool {
        let viewport = try viewport(sourceLocation: sourceLocation)
        let target = try frame(tag, sourceLocation: sourceLocation)
        return target.minY >= viewport.top - 0.5 && target.maxY <= viewport.bottom + 0.5
    }

    /// Home laid out with its page scrolled to the view tagged `tag`, as `performScrollTo` leaves it.
    static func home(_ s: HomeUiState, fontScale: Double = 1, screen: Screen = .phone, scrolledTo tag: String? = nil) throws -> Tags {
        let open = Tags.layout(fontScale: fontScale, screen: screen) { HomeFrame(s: s) }
        guard let tag else { return open }
        let scroll = try open.scroll(to: tag)
        return Tags.layout(fontScale: fontScale, screen: screen) { HomeFrame(s: s).environment(\.homeRenderScroll, scroll) }
    }
}

/// In every Sprig state at font 1.0 and 2.0, Sprig's box (its drawing can reach every edge of it)
/// touches neither the headline, the line under it, nor the streak pill.
@MainActor
func assertSprigClearsText(screen: Screen, sourceLocation: SourceLocation = #_sourceLocation) throws {
    for f in [1.0, 2.0] {
        for (total, done) in sprigStates {
            let tags = Tags.layout(fontScale: f, screen: screen) { HomeFrame(s: HomeFixtures.state(total: total, done: done)) }
            let sprig = try tags.frame("home_sprig", sourceLocation: sourceLocation)
            for tag in ["home_headline", "home_line", "home_streak"] {
                let text = try tags.frame(tag, sourceLocation: sourceLocation)
                let overlaps = sprig.minX < text.maxX && text.minX < sprig.maxX && sprig.minY < text.maxY && text.minY < sprig.maxY
                #expect(!overlaps, "\(done)/\(total) at \(f): Sprig \(sprig) overlaps \(tag) \(text)", sourceLocation: sourceLocation)
            }
        }
    }
}

/// Sprig's box bottom (its drawing is clipped there) is below the hill at both of its lower
/// corners, so its lower body is always behind the hill and never floats above it. The hill is
/// the foundation's ellipse: `(-60, crest, width + 60, crest + 96)`.
@MainActor
func assertSprigSitsBehindHill(screen: Screen, sourceLocation: SourceLocation = #_sourceLocation) throws {
    for f in [1.0, 2.0] {
        for (total, done) in hillStates {
            let tags = Tags.layout(fontScale: f, screen: screen) { HomeFrame(s: HomeFixtures.state(total: total, done: done)) }
            let width = screen.widthPoints
            let crest = try tags.top("home_crest", sourceLocation: sourceLocation)
            let sprig = try tags.frame("home_sprig", sourceLocation: sourceLocation)
            let a = width / 2 + 60
            func hillAt(_ x: Double) -> Double {
                let k = min(max((x - width / 2) / a, -1), 1)
                return crest + 48 - 48 * (1 - k * k).squareRoot()
            }
            for x in [sprig.minX, sprig.maxX] {
                #expect(
                    sprig.maxY >= hillAt(x) + 1,
                    "\(done)/\(total) at \(f), \(width)pt: Sprig's bottom \(sprig.maxY) is not below the hill (\(hillAt(x))) at x=\(x)",
                    sourceLocation: sourceLocation
                )
            }
            #expect(sprig.minY < crest, "\(done)/\(total) at \(f): Sprig's top \(sprig.minY) is under the crest \(crest)", sourceLocation: sourceLocation)
        }
    }
}

/// Home's headline ("Seven to go.", "Promise kept.") never breaks inside a word, at font 1.0, 1.3
/// and 2.0, in both layouts: every word is no wider than the headline's column in the size it is
/// drawn at, and the drawn headline keeps to that column.
@MainActor
func assertHomeHeadlineWhole(screen: Screen, sourceLocation: SourceLocation = #_sourceLocation) throws {
    let column = Double(HomeSprig.homeWidths(Int(screen.widthPoints)).textDp)
    for f in [1.0, 1.3, 2.0] {
        for total in 0...10 {
            for done in Set([0, total]) {
                let s = HomeFixtures.state(total: total, done: done)
                let words = HomeWords(s: s, textWidth: column, fontScale: f)
                for word in words.headline.split(separator: " ") {
                    let width = words.headStyle.width(text: String(word), fontScale: f)
                    #expect(width <= column, "\(done)/\(total) at \(f): \"\(word)\" is \(width)pt in a \(column)pt column", sourceLocation: sourceLocation)
                }
                let tags = Tags.layout(fontScale: f, screen: screen) { HomeFrame(s: s) }
                #expect(try tags.frame("home_headline", sourceLocation: sourceLocation).width <= column + 0.5, "\(done)/\(total) at \(f)", sourceLocation: sourceLocation)
            }
        }
    }
}

extension GoldenPixels {
    /// How far a picture may shift before a difference counts in `shareApart`.
    static let shift = 4

    /// The share of pixels that are clearly apart from `other` and stay apart when either picture
    /// may shift by up to `radius` pixels: what is left once the edges of letters, which Android's
    /// renderer and Core Text do not draw alike, and a line of text sitting a pixel or two higher
    /// are set aside. A part that is missing, in another colour or broken onto another line shows.
    func shareApart(from other: GoldenPixels, radius: Int = shift, tolerance: Int = 40) -> Double? {
        guard width == other.width, height == other.height else { return nil }
        let width = width, height = height
        return bytes.withUnsafeBufferPointer { mine in
            other.bytes.withUnsafeBufferPointer { theirs in
                func close(_ a: UnsafeBufferPointer<UInt8>, _ i: Int, _ b: UnsafeBufferPointer<UInt8>, _ j: Int) -> Bool {
                    abs(Int(a[i]) - Int(b[j])) <= tolerance && abs(Int(a[i + 1]) - Int(b[j + 1])) <= tolerance && abs(Int(a[i + 2]) - Int(b[j + 2])) <= tolerance
                }
                /// True when `a`'s pixel at (x, y) has a like pixel in `b` within `radius`.
                func near(_ a: UnsafeBufferPointer<UInt8>, _ b: UnsafeBufferPointer<UInt8>, _ x: Int, _ y: Int) -> Bool {
                    let i = (y * width + x) * 4
                    for yy in max(0, y - radius)...min(height - 1, y + radius) {
                        for xx in max(0, x - radius)...min(width - 1, x + radius) where close(a, i, b, (yy * width + xx) * 4) { return true }
                    }
                    return false
                }
                var apart = 0
                for y in 0..<height {
                    for x in 0..<width {
                        let i = (y * width + x) * 4
                        if close(mine, i, theirs, i) { continue }
                        if !near(mine, theirs, x, y) || !near(theirs, mine, x, y) { apart += 1 }
                    }
                }
                return Double(apart) / Double(width * height)
            }
        }
    }
}
