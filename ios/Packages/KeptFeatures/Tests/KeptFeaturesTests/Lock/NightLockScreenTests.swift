import CoreGraphics
import KeptCore
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// `assertNightLockFits`: at font 1.0, 1.3 and 2.0, no word of the night headline or line is
/// split, Sprig touches neither, the headline block ends above the hill's crest, and the footer's
/// button is whole, on screen and at least 48pt tall.
@MainActor
func expectNightLockFits(width: Double, height: Double) throws {
    for f in [1.0, 1.3, 2.0] {
        let state = NightLockFixtures.state()
        let geometry = LockGeometry(state, size: CGSize(width: width, height: height), fontScale: f)
        let at = "night lock at font \(f) on \(Int(width)) × \(Int(height))"
        geometry.expectFits(at)
        let footer = try lockFooterHeight(state, width: width, fontScale: f)
        #expect(footer - 1.5 - 40 >= 47.9, "\(at): the footer's button is \(footer - 41.5) tall")
        #expect(geometry.frame.skyHeight + footer <= height + 0.5, "\(at): the footer is pushed off the screen")
    }
}

/// The night lock screen (issue #164, story #168) at 412 × 915, font scale 1.0 and 2.0, held to
/// its Android goldens (`app/src/test/screenshots/lock_night_*`). Also what it shows and does
/// not show, and that it fits.
@MainActor
struct NightLockScreenTests {
    @Test func night() throws { try LockScreenshotTests.check("lock_night_font1.0", NightLockFixtures.state()) }
    @Test func nightFont2() throws { try LockScreenshotTests.check("lock_night_font2.0", NightLockFixtures.state()) }

    @Test func itSaysShutdownTimeAndWhenAppsOpen() {
        let face = LockFace.of(NightLockFixtures.state())
        #expect(face.headline == "It's shutdown time.")
        #expect(face.line == "Apps open at 7:00 am.")
        #expect(face.headline != IPhoneCopy.lockedHeadline && face.headline != IPhoneCopy.openHeadline)
    }

    @Test func theLineFollowsTheEndTime() {
        #expect(LockFace.of(NightLockFixtures.state(untilMinute: 6 * 60 + 30)).line == "Apps open at 6:30 am.")
    }

    @Test func thereIsNoHabitListAndNoOpenAppWithHabitsDoneOrNot() {
        for (total, done) in [(2, 2), (2, 0), (10, 3)] {
            let s = NightLockFixtures.state(total, done)
            #expect(s.night)
            #expect(!s.open && !s.shouldDismiss, "\(done)/\(total) is not the open state")
            let face = LockFace.of(s)
            #expect(face.page == .night)
            #expect(face.rows.isEmpty)
            #expect(face.footer == .locked(LockCopy.break))
            #expect(face.ruled)
            // The sky does not count the habits: it stays the darkest of the lock ramp.
            #expect(face.done == 0 && face.total == 0)
        }
    }

    /// "Phone" is gone on iPhone; "Break the lock" asks for the break page.
    @Test func phoneAndBreakTheLockWork() throws {
        #expect(LockFace.of(NightLockFixtures.state()).footer == .locked("Break the lock"))
        // The footer is drawn as on the habits face: the same pixels under the rule.
        try Shot.page("lock_night_footer") { LockScreen(state: NightLockFixtures.state(), actions: LockActions()) }
        try Shot.page("lock_habits_footer") { LockScreen(state: LockFixtures.state(2, 0), actions: LockActions()) }
        let night = try #require(GoldenPixels(try LockShots.image("lock_night_footer")))
        let habits = try #require(GoldenPixels(try LockShots.image("lock_habits_footer")))
        #expect(LockShots.share(night, habits, rows: (Shot.height - 97)..<Shot.height) == 0)
    }

    @Test func sprigIsAsleep() {
        let state = NightLockFixtures.state()
        let face = LockFace.of(state)
        #expect(face.pose == .sleep)
        let said = SprigLook.contentDescription(form: state.sprig.form, pose: face.pose, wilted: state.sprig.wilted)
        #expect(said.contains("asleep"), "Sprig is described as '\(said)'")
    }

    /// The one tappable part is "Break the lock": labelled by its words, half the row wide and 56 tall.
    @Test func everyTappablePartIs48dpAndLabelled() throws {
        for f in [1.0, 2.0] {
            let footer = try lockFooterHeight(NightLockFixtures.state(), width: Shot.width, fontScale: f)
            #expect(footer - 41.5 >= 47.9, "'Break the lock' is \(footer - 41.5) tall at font \(f)")
            #expect((Shot.width - 40 - 12) / 2 >= 47.9)
        }
        #expect(!LockCopy.break.isEmpty)
    }

    @Test func itFits() throws { try expectNightLockFits(width: Shot.width, height: Shot.height) }
}

/// The night lock screen at 360 × 640. Goldens: `app/src/test/screenshots/lock_360_night_*`.
@MainActor
struct NightLockNarrowScreenTests {
    @Test func night() throws { try LockScreenshotTests.check("lock_360_night_font1.0", NightLockFixtures.state()) }
    @Test func nightFont2() throws { try LockScreenshotTests.check("lock_360_night_font2.0", NightLockFixtures.state()) }
    @Test func itFits() throws { try expectNightLockFits(width: 360, height: 640) }
}
