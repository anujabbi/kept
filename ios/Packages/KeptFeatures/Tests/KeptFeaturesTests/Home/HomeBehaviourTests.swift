// Port of feature/home/HomeBehaviourTest.kt.

import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// What Home does when it is touched and how it lays itself out, at 412 × 915pt.
///
/// Where the Android test reads a node's bounds, this one lays Home out and reads where the tagged
/// view came out. Where it reads a text, this one reads what Home hands the view that draws it.
/// Where it taps, this one taps Home in a window on the Mac that runs the tests (`LiveStage`).
@MainActor
@Suite(.serialized)
struct HomeBehaviourTests {
    private func layout(_ s: HomeUiState, fontScale: Double = 1, shieldOpen: Bool = false) -> Tags {
        Tags.layout(fontScale: fontScale) { HomeFrame(s: s, shieldOpen: shieldOpen) }
    }

    @Test func tapTicksAndHoldUndoes() async throws {
        let s = HomeFixtures.state(total: 2, done: 1)
        // What Home hands its rows: the first is done, the second waits for a tap.
        let rows = s.today.habits.map(HomeHabit.of)
        #expect(rows.map(\.state) == [.done, .toDo])
        let asked = HomeCalls()
        tickHabit(rows[1], actions: asked.actions(), snap: {})
        #expect(asked.completed == [2])

        try await LiveStage.whenClicksLand {
            let calls = HomeCalls()
            let stage = LiveStage { HomeFrame(s: s, actions: calls.actions()) }
            defer { stage.close() }
            await stage.settle()
            try await stage.click("home_habit_2")
            #expect(calls.completed == [2])
            try await stage.click("home_habit_1")
            #expect(calls.completed == [2], "tapping a done row does not tick it again")
            try await stage.longClick("home_habit_1")
            #expect(calls.undone == [1])
        }
    }

    @Test func compactRowsTickAndUndoToo() async throws {
        let s = HomeFixtures.state(total: 6, done: 2)
        #expect(HomeLayout.forHabitCount(s.today.total) == .compact)
        #expect(s.today.habits.map(HomeHabit.of).map(\.state) == [.done, .done, .toDo, .toDo, .toDo, .toDo])

        try await LiveStage.whenClicksLand {
            let calls = HomeCalls()
            let stage = LiveStage { HomeFrame(s: s, actions: calls.actions()) }
            defer { stage.close() }
            await stage.settle()
            try await stage.click("home_habit_3")
            try await stage.longClick("home_habit_2")
            #expect(calls.completed == [3])
            #expect(calls.undone == [2])
        }
    }

    @Test func shieldCardOpensAndClosesOnSecondTap() async throws {
        let s = HomeFixtures.state(total: 2, done: 0)
        #expect(!layout(s).has("home_shield_card"))
        #expect(layout(s, shieldOpen: true).has("home_shield_card"))
        #expect(HomeCopy.shieldCardTitle == "Your weekly free pass")
        #expect(HomeCopy.shieldCardReady == "Miss a day and the shield saves your streak. You get a new one every week.")

        try await LiveStage.whenClicksLand {
            let stage = LiveStage { HomeFrame(s: s) }
            defer { stage.close() }
            await stage.settle()
            #expect(!stage.tags.has("home_shield_card"))
            try await stage.click("home_shield")
            #expect(stage.tags.has("home_shield_card"))
            try await stage.click("home_shield")
            #expect(!stage.tags.has("home_shield_card"))
        }
    }

    @Test func shieldCardClosesOnATapElsewhereWithoutTickingAnything() async throws {
        try await LiveStage.whenClicksLand {
            let calls = HomeCalls()
            let stage = LiveStage { HomeFrame(s: HomeFixtures.state(total: 2, done: 0), actions: calls.actions()) }
            defer { stage.close() }
            await stage.settle()
            try await stage.click("home_shield")
            #expect(stage.tags.has("home_shield_card"))
            // A tap on a habit row while the card is open only closes the card.
            try await stage.click("home_habit_1")
            #expect(!stage.tags.has("home_shield_card"))
            #expect(calls.completed.isEmpty)
        }
    }

    @Test func shieldButtonIs48dpToTouch() throws {
        let shield = try layout(HomeFixtures.state(total: 2, done: 0)).frame("home_shield")
        #expect(shield.height >= 47.9, "height \(shield.height)")
        #expect(shield.width >= 47.9, "width \(shield.width)")
    }

    @Test func usedShieldSaysSoAndExplainsTheNextOne() async throws {
        let s = HomeFixtures.state(total: 2, done: 0, shieldReady: false)
        #expect(!s.sprig.shieldAvailable)
        #expect(HomeCopy.shieldUsed == "Shield used this week")
        #expect(HomeCopy.shieldCardUsed == "You used this week's shield. A new one comes on Monday.")
        // The used shield's label is longer than "Shield ready", and so is its button.
        let used = try layout(s).frame("home_shield")
        let ready = try layout(HomeFixtures.state(total: 2, done: 0)).frame("home_shield")
        #expect(used.width > ready.width + 20)

        try await LiveStage.whenClicksLand {
            let stage = LiveStage { HomeFrame(s: s) }
            defer { stage.close() }
            await stage.settle()
            try await stage.click("home_shield")
            #expect(stage.tags.has("home_shield_card"))
        }
    }

    @Test func tappingSprigHopsAndOpensNothing() async throws {
        try await LiveStage.whenClicksLand {
            let calls = HomeCalls()
            let stage = LiveStage { HomeFrame(s: HomeFixtures.state(total: 2, done: 0), actions: calls.actions()) }
            defer { stage.close() }
            for s in [HomeFixtures.state(total: 2, done: 0), HomeFixtures.state(total: 6, done: 6)] {
                stage.show { HomeFrame(s: s, actions: calls.actions()) }
                await stage.settle()
                try await stage.click("home_sprig")
                #expect(calls.nothing, "Sprig navigates nowhere")
                // Still on Home.
                #expect(stage.tags.has("home_headline"))
            }
        }
    }

    @Test func bannersShowInOrderAndAct() async throws {
        let s = HomeFixtures.state(total: 2, done: 1, late: 0, pastDue: true, lockOff: true, firstLanding: true)
        #expect(homeBanners(s) == [
            .lockOff(body: "Screen Time access is off. Today won't count until it's back on."),
            .firstLanding(body: firstLandingBody),
            .tooLate,
        ])
        let tags = layout(s)
        let lockOff = try tags.top("home_lock_off")
        let first = try tags.top("home_first_landing")
        let late = try tags.top("home_too_late")
        #expect(lockOff < first && first < late, "lock is off, first landing, too late")

        try await LiveStage.whenClicksLand {
            let calls = HomeCalls()
            let stage = LiveStage { HomeFrame(s: s, actions: calls.actions()) }
            defer { stage.close() }
            await stage.settle()
            try await stage.click("home_lock_off")
            #expect(calls.permissions == 1)
            // "Got it" sits at the banner's top right, 16pt in.
            let banner = try stage.tags.frame("home_first_landing")
            try await stage.click(x: banner.maxX - 48, y: banner.minY + 30)
            #expect(calls.firstLanding == 1)
        }
    }

    /// iPhone only, so no Kotlin test behind it: while a lock holds, "Apps are locked" comes first
    /// among the banners and opens the in-app Locked screen; it is not shown beside "Lock is off".
    @Test func theLockedBannerComesFirstAndOpensTheLockedScreen() async throws {
        var s = HomeFixtures.state(total: 2, done: 0, firstLanding: true)
        s.lockActive = true
        #expect(homeBanners(s) == [.locked, .firstLanding(body: firstLandingBody)])
        #expect(IPhoneCopy.lockedBannerTitle == "Apps are locked" && IPhoneCopy.lockedBannerAction == "Open")
        let render = try HomeRender.draw("ios_home_locked_banner", s)
        let banner = try render.tags.frame("home_locked")
        #expect(banner.maxY <= (try render.tags.top("home_first_landing")))
        #expect(banner.height >= 48)
        // The banner is the purple tint, 20pt in from the page's sides like the others.
        #expect(abs(banner.minX - 20) < 0.5 && abs(banner.maxX - (Screen.phone.widthPoints - 20)) < 0.5)
        #expect(render.pixels.argb(atX: banner.minX + 8, y: banner.midY) == 0xFFEC_E9FF)

        var lockOff = HomeFixtures.state(total: 2, done: 0, lockOff: true)
        lockOff.lockActive = true
        #expect(!homeBanners(lockOff).contains(.locked))
        #expect(!layout(lockOff).has("home_locked"))
        #expect(!layout(HomeFixtures.state(total: 2, done: 0)).has("home_locked"))

        try await LiveStage.whenClicksLand {
            let calls = HomeCalls()
            let stage = LiveStage { HomeFrame(s: s, actions: calls.actions()) }
            defer { stage.close() }
            await stage.settle()
            try await stage.click("home_locked")
            #expect(calls.locked == 1)
            #expect(calls.permissions == 0)
        }
    }

    @Test func noHabitsShowsTheAddRow() async throws {
        let s = HomeFixtures.state(total: 0, done: 0)
        #expect(layout(s).has("home_add_first"))

        try await LiveStage.whenClicksLand {
            let calls = HomeCalls()
            let stage = LiveStage { HomeFrame(s: s, actions: calls.actions()) }
            defer { stage.close() }
            await stage.settle()
            try await stage.click("home_add_first")
            #expect(calls.habits == 1)
        }
    }

    @Test func headlineAndLineFollowProgress() {
        let s = HomeFixtures.state(total: 2, done: 1)
        #expect(s.headline == "One to go.")
        #expect(s.line == "Apps unlock when you finish, or at 9:00\u{00A0}pm.")
        #expect(HomeCopy.streak(s.sprig.streakDays) == "12 day streak")
    }

    @Test func streakPillStaysOnOneLineAtLargeFonts() throws {
        let s = HomeFixtures.state(total: 6, done: 0)
        for f in [1.0, 1.3, 2.0] {
            let pill = try layout(s, fontScale: f).frame("home_streak")
            let text = streakTextStyle.measure(text: "12 day streak", width: nil, fontScale: f)
            #expect(pill.height <= max(32, text.height) + 0.5, "one line at \(f)")
            // 12pt sides, the 14pt flame and 6pt before the words: the words have their whole width.
            #expect(pill.width >= 12 + 14 + 6 + text.width + 12 - 1, "not cut at \(f)")
            #expect(pill.maxX <= Screen.phone.widthPoints - 24, "inside the screen at \(f)")
        }
    }

    @Test func sprigNeverOverlapsTheHeadlineBlock() throws {
        try assertSprigClearsText(screen: .phone)
    }

    @Test func sprigSitsBehindTheHill() throws {
        try assertSprigSitsBehindHill(screen: .phone)
    }

    @Test func shieldIsFullyVisibleWithUpToThreeHabitsAtFontOne() throws {
        let label = DaybreakType.caption.measure(text: HomeCopy.shieldReady, width: nil).height
        for n in 1...3 {
            let tags = layout(HomeFixtures.state(total: n, done: 0))
            // The words sit in the middle of the button's 48pt.
            let bottom = try tags.frame("home_shield").midY + label / 2
            let tabTop = Screen.phone.heightPoints - 75.5
            #expect(bottom <= tabTop, "\(n) habits: 'Shield ready' ends at \(bottom), tab bar starts at \(tabTop)")
            #expect(abs(try tags.top("home_tab_bar") - tabTop) < 0.5)
        }
    }

    @Test func headlineNeverBreaksInsideAWord() throws {
        try assertHomeHeadlineWhole(screen: .phone)
    }
}
