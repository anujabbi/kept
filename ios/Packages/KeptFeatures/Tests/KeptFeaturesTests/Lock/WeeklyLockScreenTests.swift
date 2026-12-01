import CoreGraphics
import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// The weekly page's own parts measured at `width`.
@MainActor
private func weeklyGoldButtonHeight(_ w: WeeklyLockScreen, width: Double, fontScale: Double) throws -> Double {
    try naturalHeight("weekly_gold", width: width, fontScale: fontScale) {
        WeeklyDoneButton(text: w.button, onClick: {}).padding(.horizontal, 20)
    }
}

/// `assertWeeklyLockFits`: at font 1.0, 1.3 and 2.0, for each of `states`: no word of the headline
/// or the line is split, Sprig touches neither, the block ends above the hill's crest, and the
/// footer's button and the gold button are whole, on screen and at least 48pt tall.
@MainActor
func expectWeeklyLockFits(width: Double, height: Double, _ states: [(String, LockUi)]) throws {
    for f in [1.0, 1.3, 2.0] {
        for (name, state) in states {
            let at = "weekly lock (\(name)) at font \(f) on \(Int(width)) × \(Int(height))"
            let g = LockGeometry(state, size: CGSize(width: width, height: height), fontScale: f)
            // Sprig stands beside the words up to font 1.5, and steps aside above it.
            #expect((g.sprig != nil) == LockSprig.weeklyShowsSprig(f), "\(at): Sprig")
            g.expectFits(at)
            #expect(g.headlineLines <= 2, "\(at): the headline takes more than its two clauses' lines")
            let chip = try #require(g.chip)
            #expect(chip.top >= 0 && chip.right <= width, "\(at): the chip \(chip) is under the status bar or off the side")
            #expect(chip.bottom <= g.headline.top, "\(at): the chip overlaps the headline")

            let footer = try lockFooterHeight(state, width: width, fontScale: f)
            // No rule on this face: the button is the footer less its 12 and 28 of padding.
            #expect(footer - 40 >= 47.9, "\(at): the footer's button is \(footer - 40) tall")
            #expect(g.frame.skyHeight + footer <= height + 0.5, "\(at): the footer is pushed off the screen")
            // The gold button is the way out: at least 48 tall, and whole over the footer wherever
            // the screen has room for it under the week's 56 of header.
            let weekly = try #require(state.weekly)
            let gold = try weeklyGoldButtonHeight(weekly, width: width, fontScale: f)
            #expect(gold >= 47.9, "\(at): the gold button is under 48 (\(gold))")
            let room = height - g.frame.skyHeight - footer
            // The week keeps 56 at least; the rule and 12 sit over the gold button.
            if room >= 56 + gold + 25 {
                #expect(56 + 1.5 + 12 + gold <= room + 0.5, "\(at): the gold button is not whole over the footer without a scroll")
            }
        }
    }
}

@MainActor
let weeklyStates: [(String, LockUi)] = [
    ("nothing done", WeeklyLockFixtures.nothingDone()),
    ("some done", WeeklyLockFixtures.someDone()),
    ("can't hit", WeeklyLockFixtures.cantHit()),
    ("saturday", WeeklyLockFixtures.saturday()),
    ("long name", WeeklyLockFixtures.longName()),
]

/// The weekly variant of the lock screen and the habits list's "This week" row (issue #165, story
/// #175; weekly goals mockup 3) at 412 × 915, held to the Android goldens
/// (`app/src/test/screenshots/lock_weekly_*`).
@MainActor
struct WeeklyLockScreenTests {
    private func plain(_ text: String) -> String { text.replacingOccurrences(of: String(WeeklyLockCopy.nbsp), with: " ") }

    /// More is drawn on this face than on the others (the strip, the legend), so more letter and
    /// ring edges fall a pixel apart; and where the headline's longer clause is a hair too wide
    /// for the column, it is set a third of a point smaller and the hill sits a point higher.
    static let limit = 0.04
    static let limit2 = 0.055
    /// At font 2.0 Sprig steps aside and the headline has the screen's width. "3 days left, 3 to
    /// go." then fits on one line on Android with half a point to spare, and takes two here, where
    /// the letters are set a little wider; the sky is a line taller and what is under it lower.
    static let limitTwoLines = 0.13

    @Test func nothingDone() throws { try LockScreenshotTests.check("lock_weekly_nothing_done_font1.0", WeeklyLockFixtures.nothingDone(), limit: Self.limit) }
    @Test func nothingDoneFont2() throws { try LockScreenshotTests.check("lock_weekly_nothing_done_font2.0", WeeklyLockFixtures.nothingDone(), limit: Self.limit2) }
    @Test func someDone() throws { try LockScreenshotTests.check("lock_weekly_some_done_font1.0", WeeklyLockFixtures.someDone(), limit: Self.limit) }
    @Test func someDoneFont2() throws { try LockScreenshotTests.check("lock_weekly_some_done_font2.0", WeeklyLockFixtures.someDone(), limit: Self.limitTwoLines) }
    @Test func cantHit() throws { try LockScreenshotTests.check("lock_weekly_cant_hit_font1.0", WeeklyLockFixtures.cantHit(), limit: Self.limit) }
    @Test func cantHitFont2() throws { try LockScreenshotTests.check("lock_weekly_cant_hit_font2.0", WeeklyLockFixtures.cantHit(), limit: Self.limitTwoLines) }
    @Test func combined() throws { try LockScreenshotTests.check("lock_weekly_combined_font1.0", WeeklyLockFixtures.combined(), limit: Self.limit) }
    @Test func combinedFont2() throws { try LockScreenshotTests.check("lock_weekly_combined_font2.0", WeeklyLockFixtures.combined(), limit: Self.limit2) }

    @Test func exampleAReadsAsTheIssueSays() throws {
        let s = WeeklyLockFixtures.nothingDone()
        #expect(s.kind == .weekly)
        #expect(s.mode == .locked)
        let face = LockFace.of(s)
        #expect(face.weekly, "the chip shows")
        #expect(WeeklyLockCopy.chip == "Weekly goal")
        #expect(face.headline == "4 days left, 4 to go.")
        #expect(face.line == "No exercise yet this week. Do today's session to unlock.")
        guard case let .weekly(w, goalId) = face.page else {
            Issue.record("not the weekly page")
            return
        }
        #expect(goalId == 1)
        #expect(WeeklyLockCopy.section == "This week")
        #expect(plain(w.summary) == "Exercise · 0 of 4")
        #expect(w.hint == "Skip today and tomorrow locks too.")
        #expect(w.button == "Mark today's exercise done")
        #expect([w.activity, w.todayDetail] == ["Exercise", "Today"])
        #expect(face.footer == .locked(LockCopy.break))
    }

    @Test func atFont1EachClauseOfTheHeadlineHasItsOwnLine() {
        let g = LockGeometry(WeeklyLockFixtures.nothingDone(), size: CGSize(width: Shot.width, height: Shot.height), fontScale: 1)
        #expect(g.headlineLines == 2, "\"4 days left,\" and \"4 to go.\"")
    }

    @Test func theHeadlineKeepsEachClauseWhole() {
        #expect(wholeClauses("4 days left, 4 to go.") == "4\u{00A0}days\u{00A0}left, 4\u{00A0}to\u{00A0}go.")
        #expect(wholeClauses("1 day left, 1 to go.") == "1\u{00A0}day\u{00A0}left, 1\u{00A0}to\u{00A0}go.")
    }

    @Test func itShowsNeitherTheHabitListNorTheAppName() {
        let face = LockFace.of(WeeklyLockFixtures.nothingDone())
        #expect(face.rows.isEmpty)
        #expect(face.headline != IPhoneCopy.lockedHeadline)
        if case .open = face.footer { Issue.record("the open button shows") }
        if case .weekly = face.page {} else { Issue.record("not the weekly page") }
    }

    @Test func theStripSaysEachDay() throws {
        let s = WeeklyLockFixtures.someDone()
        let w = try #require(s.weekly)
        #expect(w.days.map(\.spoken) == [
            "Sunday, skipped", "Monday, skipped", "Tuesday, skipped", "Wednesday, done", "Thursday, today, not done yet", "Friday, coming up", "Saturday, coming up",
        ])
        #expect(w.line == "1 of 4 done. Do today's session to unlock.")
        #expect(w.headline == "3 days left, 3 to go.")
    }

    @Test func theCantHitLineAndTheSingularHeadline() throws {
        let cant = try #require(WeeklyLockFixtures.cantHit().weekly)
        #expect(cant.headline == "2 days left, 3 to go.")
        #expect(cant.line == "You can't hit 4 this week, but today still counts.")
        let saturday = try #require(WeeklyLockFixtures.saturday().weekly)
        #expect(saturday.headline == "1 day left, 1 to go.")
        #expect(saturday.line == "3 of 4 done. Do today's session to unlock.")
        // Tomorrow is a new week with 7 days for 4: the hint would be untrue, so it is left out.
        #expect(saturday.hint == nil)
    }

    /// The taps are in `LockLiveTests`; here, that both are about this goal.
    @Test func theButtonAndTheTodayRowBothMarkThisGoalDone() {
        guard case let .weekly(w, goalId) = LockFace.of(WeeklyLockFixtures.nothingDone()).page else {
            Issue.record("not the weekly page")
            return
        }
        #expect(goalId == 1)
        #expect(w.activity == "Exercise" && w.button == "Mark today's exercise done")
    }

    @Test func phoneAndBreakTheLockWork() {
        let face = LockFace.of(WeeklyLockFixtures.nothingDone())
        #expect(face.footer == .locked("Break the lock"))
        #expect(!face.ruled, "the rule is over the gold button")
    }

    @Test func withTwoMustDoGoalsItIsAboutTheFirstAndThenTheSecond() throws {
        let exercise = WeeklyLockFixtures.goal(1, "Exercise", 4, WeeklyLockFixtures.wednesday)
        let practice = WeeklyLockFixtures.goal(2, "Practice", 7, WeeklyLockFixtures.wednesday, 0, 1, 2)
        let first = WeeklyLockFixtures.state(2, 2, exercise, practice)
        guard case let .weekly(w1, id1) = LockFace.of(first).page else {
            Issue.record("not the weekly page")
            return
        }
        #expect(w1.button == "Mark today's exercise done" && id1 == 1)
        // Exercise logged: the lock still holds for Practice, and the screen is now about it.
        let s = WeeklyLockFixtures.state(2, 2, WeeklyLockFixtures.goal(1, "Exercise", 4, WeeklyLockFixtures.wednesday, 3), practice)
        #expect(s.mode == .locked)
        guard case let .weekly(w2, id2) = LockFace.of(s).page else {
            Issue.record("not the weekly page")
            return
        }
        #expect(w2.headline == "4 days left, 4 to go.")
        #expect(w2.line == "3 of 7 done. Do today's session to unlock.")
        #expect(plain(w2.summary) == "Practice · 3 of 7")
        #expect(w2.button == "Mark today's practice done" && id2 == 2)
    }

    @Test func aHabitAndAMustDoSessionShareTheHabitsList() throws {
        let s = WeeklyLockFixtures.combined()
        #expect(s.kind == .habits)
        #expect(s.weekly == nil)
        let calls = LockCalls()
        let face = LockFace.of(s)
        #expect(face.headline == IPhoneCopy.lockedHeadline)
        #expect(face.page == .habits)
        #expect(!face.weekly, "no chip")
        let row = try #require(face.rows.first { $0.tag == "lock_weekly_row_1" })
        #expect([row.title, row.detail] == ["Swim", "This week"])
        #expect(row.state == .toDo)
        row.tick(calls.actions())
        #expect(calls.weeklyLogged == [1])
        #expect(calls.completed.isEmpty)
    }

    @Test func aGoalWithATargetShowsItOnTheTodayRowAndOnTheHabitsFacesRow() throws {
        let s = WeeklyLockFixtures.state(2, 2, WeeklyLockFixtures.goal(1, "Exercise", 4, WeeklyLockFixtures.wednesday, target: (30, "min")))
        let w = try #require(s.weekly)
        #expect([w.activity, plain(w.todayDetail)] == ["Exercise", "Today · 30 min"])
        #expect(plain(w.summary) == "Exercise · 0 of 4", "the summary keeps its cadence")
    }

    @Test func theHabitsFacesWeeklyRowCarriesTheTarget() throws {
        let calls = LockCalls()
        let s = WeeklyLockFixtures.state(2, 1, WeeklyLockFixtures.goal(1, "Swim", 4, WeeklyLockFixtures.wednesday, target: (30, "min")))
        let row = try #require(LockFace.of(s).rows.first { $0.tag == "lock_weekly_row_1" })
        #expect([row.title, plain(row.detail)] == ["Swim", "This week · 30 min"])
        row.tick(calls.actions())
        #expect(calls.weeklyLogged == [1])
    }

    @Test func tickingOnlyTheHabitKeepsTheLockAndTurnsToTheWeeklyVariant() {
        let s = WeeklyLockFixtures.state(2, 2, WeeklyLockFixtures.goal(1, "Exercise", 4, WeeklyLockFixtures.wednesday))
        #expect(s.mode == .locked, "habits done, the session not")
        #expect(!s.open)
        #expect(s.kind == .weekly)
    }

    @Test func loggingOnlyTheSessionKeepsTheLockAndItsRowCanBeUndone() throws {
        let s = WeeklyLockFixtures.state(2, 1, WeeklyLockFixtures.goal(1, "Exercise", 4, WeeklyLockFixtures.wednesday, 3))
        #expect(s.mode == .locked)
        #expect(s.kind == .habits)
        let calls = LockCalls()
        let row = try #require(LockFace.of(s).rows.first { $0.tag == "lock_weekly_row_1" })
        #expect(row.title == "Exercise" && row.state == .done, "a logged session stays as a done row")
        row.undo(calls.actions())
        #expect(calls.weeklyUndone == [1])
    }

    @Test func bothDoneOpensTheScreen() {
        let s = WeeklyLockFixtures.state(2, 2, WeeklyLockFixtures.goal(1, "Exercise", 4, WeeklyLockFixtures.wednesday, 3))
        #expect(s.mode == .open)
        let face = LockFace.of(s)
        #expect(face.headline == IPhoneCopy.openHeadline)
        #expect(face.footer == .open(IPhoneCopy.openDone))
    }

    @Test func aGoalThatIsNotMustDoAddsNothingToTheHabitsList() {
        let monday = WeeklyLockFixtures.sunday.plusDays(1)
        let s = WeeklyLockFixtures.state(2, 1, WeeklyLockFixtures.goal(1, "Exercise", 4, monday, 0))
        #expect(s.weeklyRows.isEmpty)
        #expect(!LockFace.of(s).rows.contains { $0.weekly })
    }

    @Test func nightLockdownKeepsItsOwnScreenOverAMustDoSession() {
        var s = WeeklyLockFixtures.nothingDone()
        s.reason = .night
        s.lock?.settings.nightLockEnabled = true
        #expect(s.kind == .night)
        #expect(s.weekly == nil)
        let face = LockFace.of(s)
        #expect(face.headline == "It's shutdown time.")
        #expect(face.page == .night)
        #expect(!face.weekly)
    }

    @Test func afterTheGiveUpTimeTheScreenGetsOutOfTheWay() {
        var s = WeeklyLockFixtures.nothingDone()
        s.lockActive = false
        s.blockedStillLocked = false
        s.reason = nil
        #expect(s.mode == .dismiss)
    }

    /// The rows, the gold button and "Break the lock" are each at least 48 tall at font 1.0 and 2.0.
    @Test func everyTappablePartIs48dpAndLabelled() throws {
        for f in [1.0, 2.0] {
            for s in [WeeklyLockFixtures.nothingDone(), WeeklyLockFixtures.combined()] {
                let face = LockFace.of(s)
                let footer = try lockFooterHeight(s, width: Shot.width, fontScale: f)
                #expect(footer - (face.ruled ? 41.5 : 40) >= 47.9, "'Break the lock' is under 48 at font \(f)")
                if let w = s.weekly {
                    #expect(try weeklyGoldButtonHeight(w, width: Shot.width, fontScale: f) >= 47.9)
                    let today = try naturalHeight("weekly_today", width: Shot.width, fontScale: f) {
                        DaybreakHabitRow(title: w.activity, detail: w.todayDetail, state: .toDo, onTick: {}, onUndo: {}, night: true).padding(.horizontal, 20)
                    }
                    #expect(today >= 47.9, "today's row is \(today) tall at font \(f)")
                    #expect(!w.button.isEmpty && !w.activity.isEmpty)
                }
                for row in face.rows { #expect(!row.title.isEmpty) }
            }
        }
    }

    /// What VoiceOver is told a tap on today's row does: the row is the shared habit row, still to do.
    @Test func theTodayRowSaysWhatATapDoes() throws {
        let w = try #require(WeeklyLockFixtures.nothingDone().weekly)
        #expect(w.todayDetail == WeeklyLockCopy.today)
        // `DaybreakHabitRow` gives a to-do row that is not a photo habit the hint "Mark done".
        #expect(LockFace.of(WeeklyLockFixtures.combined()).rows.allSatisfy { !$0.photo })
    }

    @Test func itFits() throws { try expectWeeklyLockFits(width: Shot.width, height: Shot.height, weeklyStates) }
}

/// The weekly variant at 360 × 640. Goldens: `app/src/test/screenshots/lock_360_weekly_*`.
@MainActor
struct WeeklyLockNarrowScreenTests {
    @Test func nothingDone() throws { try LockScreenshotTests.check("lock_360_weekly_nothing_done_font1.0", WeeklyLockFixtures.nothingDone(), limit: WeeklyLockScreenTests.limit) }
    @Test func nothingDoneFont2() throws { try LockScreenshotTests.check("lock_360_weekly_nothing_done_font2.0", WeeklyLockFixtures.nothingDone(), limit: WeeklyLockScreenTests.limit2) }
    @Test func itFits() throws { try expectWeeklyLockFits(width: 360, height: 640, weeklyStates) }
}
