// Port of feature/recap/RecapBehaviourTest.kt.

import Foundation
import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// What the recap does: the kept-day moment (bar grows, knob, petals once), reduce motion, the
/// buttons for each outcome, the copy with real numbers, no "Time off apps", and every state
/// fitting at 390 × 844.
///
/// Android drives a Compose test clock and reads tagged nodes. Here a frame of the moment is drawn
/// with the page's clock frozen at a millisecond and read back from its pixels; what starts the
/// moment is checked on `RecapMoment`, and the words and buttons on `RecapContent.words`.
@MainActor
struct RecapBehaviourTests {
    private static let screen = RecapFits.screen(390, 844)

    private struct Frame {
        let pixels: Pixels
        let metrics: RecapMetrics
        /// The bar's and the fill's widths in points, or nil when the page has no bar.
        let bar: Double?
        let fill: Double?
    }

    /// The page as it stands `ms` into the moment (the Android tests' `show`, then the clock moved on).
    private func show(_ ui: RecapUi, reduceMotion: Bool, playIntro: Bool, at ms: Int, name: String = "recap_behaviour") throws -> Frame {
        let recorder = RecapMetricsRecorder()
        let view = KeptTheme(reduceMotion: reduceMotion) {
            RecapContent(s: ui, onClose: {}, playIntro: playIntro, clock: .frozen(ms: ms))
                .environment(\.recapMetrics, recorder)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(DaybreakColors.cream)
        }
        .environment(\.keptStaticRender, true)
        .environment(\.displayScale, Shot.scale)
        let image = try Render.png(view, width: Self.screen.width, height: Self.screen.height, scale: Shot.scale, name: name).image
        let pixels = Pixels(image, scale: Shot.scale)
        guard let metrics = recorder.last else { throw PageGolden.Failure.missing("the layout of \(name)") }
        guard case .toward(let toward) = RecapProgress.of(streak: ui.record?.streakEnd ?? 0, grows: ui.outcome == .kept) else {
            return Frame(pixels: pixels, metrics: metrics, bar: nil, fill: nil)
        }
        // The bar's rows and right end are where its track shows; the knob's white middle sits
        // 7pt left of the fill's end (26pt wide, running 6pt past the fill).
        let track: UInt32 = 0xFFDC_D6FA
        var rows = (top: Int.max, bottom: -1)
        var right = -1
        for y in Int(metrics.statsTop * pixels.scale)..<min(pixels.height, Int(metrics.buttonTop * pixels.scale)) {
            for x in 0..<pixels.width where pixels.argb(x: x, y: y) == track {
                rows = (min(rows.top, y), max(rows.bottom, y))
                right = max(right, x)
            }
        }
        guard right >= 0 else { throw PageGolden.Failure.missing("the bar in \(name)") }
        let width = RecapFits.barWidth(toward, widthDp: Self.screen.width, fontScale: 1)
        let left = Double(right + 1) / pixels.scale - width
        var knob = (left: Int.max, right: -1)
        for y in rows.top...rows.bottom {
            for x in max(0, Int(left * pixels.scale) - 20)..<right where pixels.argb(x: x, y: y) == 0xFFFF_FFFF {
                knob = (min(knob.left, x), max(knob.right, x))
            }
        }
        guard knob.right >= 0 else { throw PageGolden.Failure.missing("the knob in \(name)") }
        let centre = Double(knob.left + knob.right + 1) / 2 / pixels.scale
        return Frame(pixels: pixels, metrics: metrics, bar: width, fill: centre + 7 - left)
    }

    /// How many pixels of the sky differ between two drawings: the petals, when one has them.
    private func skyDifference(_ a: Frame, _ b: Frame) -> Int {
        var count = 0
        for y in 0..<Int(a.metrics.skyHeight * a.pixels.scale) {
            for x in 0..<a.pixels.width where a.pixels.argb(x: x, y: y) != b.pixels.argb(x: x, y: y) { count += 1 }
        }
        return count
    }

    /// Whether petals are in the air in `frame`: its sky differs from the page at rest.
    private func petals(_ frame: Frame, _ ui: RecapUi) throws -> Int {
        let rest = try show(ui, reduceMotion: true, playIntro: false, at: 0, name: "recap_behaviour_rest")
        return skyDifference(frame, rest) > 0 ? 1 : 0
    }

    private func close(_ a: Double?, _ b: Double, _ by: Double = 1) -> Bool {
        guard let a else { return false }
        return abs(a - b) <= by
    }

    @Test func onAKeptDayTheBarGrowsFromYesterdayToToday() throws {
        var t = 16
        var frame = try show(RecapFixtures.kept, reduceMotion: false, playIntro: true, at: t)
        let w = try #require(frame.bar)
        #expect(close(frame.fill, w * 4 / 7), "starts at yesterday, 4 of 7: \(String(describing: frame.fill)) of \(w)")
        t += RecapMotion.growDelayMs - 100
        frame = try show(RecapFixtures.kept, reduceMotion: false, playIntro: true, at: t)
        #expect(close(frame.fill, w * 4 / 7), "waits 0.9s")
        t += 100 + RecapMotion.growMs / 2
        frame = try show(RecapFixtures.kept, reduceMotion: false, playIntro: true, at: t)
        #expect((frame.fill ?? 0) > w * 4 / 7 + 2, "growing at 1.5s: \(String(describing: frame.fill))")
        t += RecapMotion.growMs
        frame = try show(RecapFixtures.kept, reduceMotion: false, playIntro: true, at: t)
        #expect(close(frame.fill, w * 5 / 7), "today, 5 of 7, by 2.1s")
        // "played once": the moment is decided once and then holds, whatever `playIntro` says next.
        var moment = RecapMoment()
        #expect(moment.plays(kept: true, playIntro: true, reduce: false))
        moment.decide(kept: true, playIntro: true, reduce: false)
        #expect(moment.plays(kept: true, playIntro: false, reduce: false))
        moment.decide(kept: true, playIntro: false, reduce: false)
        #expect(moment.play)
    }

    @Test func petalsFallOnceOnAKeptDay() throws {
        var t = 16
        // The first petals are still clear at the first frame; a moment later they show.
        #expect(RecapMotion.petalProgress(p: RecapMotion.petals[0], ms: t) != nil)
        #expect(try petals(show(RecapFixtures.kept, reduceMotion: false, playIntro: true, at: 400), RecapFixtures.kept) == 1)
        t += RecapMotion.petalsEndMs - 200
        #expect(try petals(show(RecapFixtures.kept, reduceMotion: false, playIntro: true, at: t), RecapFixtures.kept) == 1, "still falling")
        t += 400
        #expect(try petals(show(RecapFixtures.kept, reduceMotion: false, playIntro: true, at: t), RecapFixtures.kept) == 0, "gone once fallen")
        t += 5_000
        #expect(try petals(show(RecapFixtures.kept, reduceMotion: false, playIntro: true, at: t), RecapFixtures.kept) == 0, "never again")
        // The page's own clock stops at the end and stays there.
        var moment = RecapMoment()
        moment.decide(kept: true, playIntro: true, reduce: false)
        let start = Date(timeIntervalSince1970: 1_000)
        #expect(moment.elapsed(play: true, now: start) == 0)
        moment.startedAt = start
        #expect(moment.elapsed(play: true, now: start.addingTimeInterval(1.5)) == 1_500)
        #expect(moment.elapsed(play: true, now: start.addingTimeInterval(60)) == RecapMotion.endMs)
        moment.over = true
        #expect(moment.elapsed(play: true, now: start.addingTimeInterval(0.1)) == RecapMotion.endMs)
    }

    @Test func reduceMotionShowsTodayAtOnceWithNoPetals() throws {
        var frame = try show(RecapFixtures.kept, reduceMotion: true, playIntro: true, at: 16)
        let w = try #require(frame.bar)
        #expect(close(frame.fill, w * 5 / 7))
        #expect(try petals(frame, RecapFixtures.kept) == 0)
        frame = try show(RecapFixtures.kept, reduceMotion: true, playIntro: true, at: 3_016)
        #expect(close(frame.fill, w * 5 / 7))
        #expect(try petals(frame, RecapFixtures.kept) == 0)
        // "nothing played"
        #expect(!RecapMoment().plays(kept: true, playIntro: true, reduce: true))
    }

    @Test func otherOutcomesHaveNoMoment() throws {
        for ui in [RecapFixtures.shield, RecapFixtures.lockOff, RecapFixtures.slipped, RecapFixtures.tooLate, RecapFixtures.writtenOff] {
            let frame = try show(ui, reduceMotion: false, playIntro: true, at: 16)
            #expect(try petals(frame, ui) == 0)
            let w = try #require(frame.bar)
            #expect(close(frame.fill, max(16, w * RecapFixtures.fraction(ui))), "\(String(describing: frame.fill)) of \(w)")
            #expect(!RecapMoment().plays(kept: RecapContent(s: ui, onClose: {}).kept, playIntro: true, reduce: false))
        }
    }

    @Test func aRecreatedScreenDoesNotReplay() throws {
        let frame = try show(RecapFixtures.kept, reduceMotion: false, playIntro: false, at: 16)
        #expect(try petals(frame, RecapFixtures.kept) == 0)
        let w = try #require(frame.bar)
        #expect(close(frame.fill, w * 5 / 7))
        #expect(!RecapMoment().plays(kept: true, playIntro: false, reduce: false))
    }

    @Test func theMomentWaitsForTheRecordToLoad() throws {
        var moment = RecapMoment()
        // No record yet: nothing to play, and the decision made for it does not stand once it loads.
        let empty = RecapContent(s: RecapUi(), onClose: {}, playIntro: true)
        #expect(!moment.plays(kept: empty.kept, playIntro: true, reduce: false))
        moment.decide(kept: empty.kept, playIntro: true, reduce: false)
        #expect(!moment.play)
        let loaded = RecapContent(s: RecapFixtures.kept, onClose: {}, playIntro: true)
        #expect(moment.plays(kept: loaded.kept, playIntro: true, reduce: false))
        moment.decide(kept: loaded.kept, playIntro: true, reduce: false)
        #expect(moment.play)
        #expect(try petals(show(RecapFixtures.kept, reduceMotion: false, playIntro: true, at: 400), RecapFixtures.kept) == 1)
    }

    @Test func theViewModelPlaysTheMomentOncePerShowing() throws {
        let clock = TestClock(LocalDate(2026, 11, 21).atTime(12, 0).toInstant(zone: .gmt))
        let deps = try Dependencies.inMemory(time: clock.time)
        let vm = RecapViewModel(deps: deps, date: "2026-11-20")
        #expect(vm.introPending)
        vm.introStarted()
        #expect(!vm.introPending)
    }

    @Test func keptSharesTheLookAndOthersOpenTheSprigTab() {
        var sprigs = 0
        var done = 0
        var shared: [ShareCard.Content] = []
        func content(_ ui: RecapUi) -> RecapContent {
            RecapContent(s: ui, onClose: { done += 1 }, onOpenSprigs: { sprigs += 1 }, onShare: { shared.append($0) })
        }
        #expect(content(RecapFixtures.kept).words.second == "Share this look")
        for ui in [RecapFixtures.shield, RecapFixtures.lockOff, RecapFixtures.slipped, RecapFixtures.tooLate, RecapFixtures.writtenOff] {
            #expect(content(ui).words.second == "See my Sprigs")
            content(ui).onSecond()
        }
        #expect(sprigs == 5)
        #expect(shared.isEmpty)
        #expect(content(RecapFixtures.writtenOff).words.doneButton == "Done")
        content(RecapFixtures.writtenOff).onDone()
        #expect(done == 1)
        // What Android hands the share card on a kept day.
        content(RecapFixtures.kept).onSecond()
        #expect(sprigs == 5)
        #expect(shared == [ShareCard.Content(spec: SprigSpec(form: .bloom, pose: .cheer), headline: "Day 12 kept", subline: "2 of 2 habits")])
    }

    @Test func copyAndStatsUseTheRealNumbers() {
        func check(_ ui: RecapUi, _ headline: String, _ line: String, _ done: String, _ broken: String, _ brokenLabel: String, _ next: String, _ count: String) {
            let words = RecapContent(s: ui, onClose: {}).words
            #expect(words.headline == headline)
            #expect(words.line == line)
            #expect(words.done == done)
            #expect(words.doneLabel == "habits done")
            #expect(words.broken == broken)
            #expect(words.brokenLabel == brokenLabel)
            #expect(words.next == next)
            #expect(words.count == count)
            #expect(!words.all.contains { $0.contains("Time off apps") })
            #expect(!words.all.contains { $0.contains("off apps") })
        }
        let nb = "\u{00A0}"
        check(RecapFixtures.kept, "Promise kept.", "12 days running.", "2\(nb)of\(nb)2", "0", "locks broken", "Thicket in 2 days", "Day 12 of 14")
        check(RecapFixtures.shield, "Shield saved it.", "Your weekly shield kept the 12-day streak alive.", "1\(nb)of\(nb)2", "0", "locks broken", "Thicket in 2 days", "Day 12 of 14")
        check(
            RecapFixtures.lockOff, "The lock was off.", "That one is on us. Today does not count, but your 12-day streak is safe.",
            "2\(nb)of\(nb)2", "0", "locks broken", "Thicket in 2 days", "Day 12 of 14"
        )
        check(RecapFixtures.slipped, "The promise slipped.", "Streak reset. Tomorrow is fresh.", "1\(nb)of\(nb)2", "1", "lock broken", "Bud in 3 days", "Day 0 of 3")
        check(RecapFixtures.tooLate, "Too late to count.", "Everything got ticked after the give-up time. Streak reset.", "2\(nb)of\(nb)2", "0", "locks broken", "Bud in 3 days", "Day 0 of 3")
        check(
            RecapFixtures.writtenOff, "Day written off.", "A fourth break this week. Streak reset, and the shield could not save it.",
            "1\(nb)of\(nb)2", "4", "locks broken", "Bud in 3 days", "Day 0 of 3"
        )
    }

    @Test func aDayMissedOnlyByAWeeklySessionNamesTheGoal() throws {
        func words(_ ui: RecapUi) -> RecapWords { RecapContent(s: ui, onClose: {}).words }
        let nb = "\u{00A0}"
        // Both habits were done, so it is not "Too late to count.": the session is what slipped.
        var current = RecapFixtures.weekly
        #expect(words(current).headline == "The promise slipped.")
        #expect(words(current).line == "Exercise wasn't logged in time. Streak reset. Tomorrow is fresh.")
        #expect(words(current).done == "2\(nb)of\(nb)2")
        #expect(words(current).second == "See my Sprigs")

        // Not the day that reset the streak: no claim of a reset.
        current.streakReset = false
        #expect(words(current).line == "Exercise wasn't logged in time. Tomorrow is fresh.")

        // Saved by the shield: it still says what the shield was for.
        current = RecapFixtures.weeklyShield
        #expect(words(current).headline == "Shield saved it.")
        #expect(words(current).line == "Exercise wasn't logged in time. Your weekly shield kept the 12-day streak alive.")
        // Two goals due and both missed.
        current = RecapFixtures.weeklyLong
        #expect(words(current).line == "Practice guitar with friends and Read one chapter of my novel weren't logged in time. Your weekly shield kept the 12-day streak alive.")

        // A must-do day that was kept, and a day with its own reason, name no goal.
        current = RecapFixtures.kept
        var record = try #require(current.record)
        record.weeklyDue = 1
        record.weeklyDone = 1
        current.record = record
        #expect(words(current).line == "12 days running.")
        current = RecapFixtures.writtenOff
        record = try #require(current.record)
        record.weeklyDue = 1
        record.weeklyMissed = "Exercise"
        current.record = record
        #expect(words(current).line == "A fourth break this week. Streak reset, and the shield could not save it.")
    }

    @Test func theFinalFormHasNoBar() throws {
        let content = RecapContent(s: RecapFixtures.final, onClose: {})
        #expect(content.words.final == "Sprig is Celestial, the final form.")
        // No bar and no next form: the card is the final line beside the one Sprig.
        #expect(content.progress == .final(form: .celestial))
        #expect(content.words.next == nil)
        #expect(content.words.count == nil)
        let frame = try show(RecapFixtures.final, reduceMotion: true, playIntro: false, at: 0)
        #expect(frame.bar == nil)
        var track = 0
        for y in Int(frame.metrics.statsTop * frame.pixels.scale)..<frame.pixels.height {
            for x in 0..<frame.pixels.width where frame.pixels.argb(x: x, y: y) == 0xFFDC_D6FA { track += 1 }
        }
        #expect(track == 0)
    }

    @Test func theProgressCardShowsBothForms() throws {
        let content = RecapContent(s: RecapFixtures.kept, onClose: {})
        guard case .toward(let toward) = content.progress else {
            Issue.record("no bar on a kept day at 12")
            return
        }
        // What VoiceOver reads for the two small Sprigs.
        let from = SprigLook.contentDescription(form: toward.from, pose: .idle)
        let to = SprigLook.contentDescription(form: toward.to, pose: .idle)
        #expect(from.hasPrefix("Sprig, Bloom"), "\(from)")
        #expect(to.hasPrefix("Sprig, Thicket"), "\(to)")
        // Mini Sprigs are under 100pt, so they are drawn still.
        #expect(48 < SprigView.sprigAnimateMin)
    }

    @Test func everyStateFits() throws {
        try RecapFits.assertRecapFits(Self.screen)
    }
}
