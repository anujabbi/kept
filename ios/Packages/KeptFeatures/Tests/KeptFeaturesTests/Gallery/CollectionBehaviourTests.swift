// Port of feature/gallery/CollectionBehaviourTest.kt.

import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// What the Sprig tab does when touched (issue #131).
///
/// Android taps tagged nodes in a Compose rule. Here each card is read from `GalleryContent.cards`,
/// which is what the grid draws and what its buttons call.
@MainActor
struct CollectionBehaviourTests {
    private func show(_ s: GalleryUi, onOpen: @escaping (SprigForm) -> Void = { _ in }) -> GalleryContent {
        GalleryContent(s: s, onOpenForm: onOpen)
    }

    private func card(_ content: GalleryContent, _ form: SprigForm) throws -> FormCardModel {
        try #require(content.cards.first { $0.tile.form == form })
    }

    @Test func tappingAReachedFormOpensItsShareFlow() throws {
        var opened: [SprigForm] = []
        let content = show(CollectionFixtures.day12) { opened.append($0) }
        for f in [SprigForm.sprig, .bud, .bloom] {
            let click = try #require(try card(content, f).onClick, "\(f) has no click")
            click()
        }
        #expect(opened == [.sprig, .bud, .bloom])
    }

    @Test func lockedFormsHaveNoClickAndDoNothingWhenTapped() throws {
        var opened: [SprigForm] = []
        let content = show(CollectionFixtures.day12) { opened.append($0) }
        for f in [SprigForm.thicket, .grove, .ancient, .celestial] {
            let card = try card(content, f)
            #expect(card.onClick == nil, "\(f) has a click")
            card.onClick?()
        }
        #expect(opened == [])
    }

    @Test func cardsReadTheirStateToTalkback() throws {
        let content = show(CollectionFixtures.day12)
        func desc(_ f: SprigForm) throws -> String { try card(content, f).description }
        #expect(try desc(.bud) == "Bud, reached")
        #expect(try desc(.bloom) == "Bloom, you are here")
        #expect(try desc(.thicket) == "Thicket, locked, unlocks at day 14")
        // The tags the Android tests find the cards by.
        #expect(content.cards.map(\.tag) == [
            "collection_form_SPRIG", "collection_form_BUD", "collection_form_BLOOM", "collection_form_THICKET",
            "collection_form_GROVE", "collection_form_ANCIENT", "collection_form_CELESTIAL",
        ])
    }

    /// QA on #125: reaching a form twice (two gallery rows) must not count it twice.
    @Test func theCountIsOfDistinctFormsNotGalleryRows() {
        let d = LocalDate.of(2026, 9, 1)
        let cards = [
            GalleryCard(id: 1, form: .bud, unlockedDate: d, streakAtUnlock: 3, seen: true),
            GalleryCard(id: 2, form: .bloom, unlockedDate: d.plusDays(4), streakAtUnlock: 7, seen: true),
            GalleryCard(id: 3, form: .bud, unlockedDate: d.plusDays(20), streakAtUnlock: 3, seen: true),
            GalleryCard(id: 4, form: .bloom, unlockedDate: d.plusDays(24), streakAtUnlock: 7, seen: true),
        ]
        #expect(show(GalleryUi(cards: cards, state: SprigState(streakDays: 8))).words.count == "3 of 7 reached")
    }

    @Test func theHeroShowsTheCurrentFormTheStreakAndTheNextForm() {
        let words = show(CollectionFixtures.day12).words
        #expect(words.headline == "Bloom")
        #expect(words.day == "Day 12 of your streak")
        #expect(words.pill == "Thicket\u{00A0}in\u{00A0}2\u{00A0}days")
    }

    @Test func theFinalFormSaysSo() {
        let words = show(CollectionFixtures.day100).words
        #expect(words.headline == "Celestial")
        #expect(words.pill == "Final form")
        #expect(words.count == "7 of 7 reached")
    }

    /// Sprig on the sky takes touches: at every screen width it is drawn at 100pt or more.
    @Test func sprigOnTheSkyIsInteractive() throws {
        let m = try CollectionShots("_360").layout(CollectionFixtures.day12, 1)
        #expect(m.sprigSize >= SprigView.sprigAnimateMin)
        for screen in [320, 360, 375, 393, 412, 440] {
            #expect(Double(CollectionSprig.widths(screen).sprigDp) >= SprigView.sprigAnimateMin)
        }
    }

    /// The whole page scrolls, Sprig and the sky with it; the tab bar stays where it is.
    ///
    /// What can be checked without a finger: at 360 × 640 the page is taller than the room above
    /// the tab bar, so it scrolls; and its last card ends above the page's own bottom margin, so
    /// it scrolls clear of the tab bar. The tab bar is not part of the page at all.
    @Test func thePageScrollsAndTheTabBarStaysFixed() throws {
        let shots = try CollectionShots("_360")
        let last = try shots.lastCardBottom(CollectionFixtures.day12, 1)
        let viewport = shots.screen.height - CollectionShots.tabBar
        #expect(last + 28 > viewport, "the page (\(last + 28)pt) fits the screen (\(viewport)pt) and would not scroll")
        #expect(viewport > 0)
    }

    /// The share flow takes the form's first gallery entry; Sprig itself has none.
    @Test func sharingAFormUsesWhenItWasFirstReached() {
        let d = LocalDate.of(2026, 9, 1)
        let cards = [
            GalleryCard(id: 1, form: .bud, unlockedDate: d.plusDays(20), streakAtUnlock: 3, seen: true),
            GalleryCard(id: 2, form: .bud, unlockedDate: d, streakAtUnlock: 3, seen: true),
        ]
        let state = SprigState(streakDays: 2)
        let bud = FormShare.of(form: .bud, cards: cards, state: state)
        #expect(bud == FormShare(form: .bud, streak: 3, date: d))
        #expect(bud.content().headline == "Sprig became Bud")
        #expect(bud.content().subline == "Reached 1 September 2026")
        #expect(bud.sheetLine == "Reached at a 3-day streak")
        let sprig = FormShare.of(form: .sprig, cards: cards, state: state)
        #expect(sprig == FormShare(form: .sprig, streak: 2, date: nil, current: true))
        #expect(sprig.content().headline == "Day 2 with Sprig")
        #expect(sprig.content().subline == "Where everyone starts")
        // A form below the current one with no entry (an old install) falls back to its threshold.
        #expect(FormShare.of(form: .bloom, cards: [], state: SprigState(streakDays: 20)) == FormShare(form: .bloom, streak: 7, date: nil))
    }

    /// QA on PR #145: a 100-day user sharing Sprig must not post "Day 0 with Sprig".
    @Test func sharingSprigOncePassedNeverSaysDay0() {
        for streak in [3, 12, 100] {
            let share = FormShare.of(form: .sprig, cards: CollectionFixtures.cards(streak), state: SprigState(streakDays: streak))
            let c = share.content()
            #expect(c.headline == "Where it all started", "at \(streak)")
            #expect(c.subline == "Every promise starts small.", "at \(streak)")
            #expect(!c.headline.contains("Day 0"), "at \(streak): \(c.headline)")
        }
        // While Sprig is current it keeps the real streak.
        let now = FormShare.of(form: .sprig, cards: CollectionFixtures.cards(2), state: SprigState(streakDays: 2)).content()
        #expect(now.headline == "Day 2 with Sprig")
        let day0 = FormShare.of(form: .sprig, cards: [], state: SprigState(streakDays: 0)).content()
        #expect(day0.headline == "Day 0 with Sprig")
    }
}
