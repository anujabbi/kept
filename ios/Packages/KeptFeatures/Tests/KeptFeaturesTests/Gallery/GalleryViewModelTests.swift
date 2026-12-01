// Not a port: the Sprig tab's view model over an in-memory store, and the form's sheet drawn on
// its own. The Android tests build `GalleryUi` by hand and never open the sheet.

import Foundation
import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

@MainActor
struct GalleryViewModelTests {
    private func deps() throws -> Dependencies {
        try Dependencies.inMemory(time: TestClock(LocalDate(2026, 12, 1).atTime(8, 0).toInstant(zone: .gmt)).time)
    }

    @Test func startsEmpty() throws {
        #expect(GalleryViewModel(deps: try deps()).state == GalleryUi())
    }

    /// The gallery's rows and Sprig's state reach the page together, and a new unlock follows.
    @Test func followsTheGalleryAndTheStreak() async throws {
        let deps = try deps()
        var sprig = SprigState()
        sprig.streakDays = 12
        sprig.bestStreak = 12
        try await deps.sprig.write(sprig)
        try await deps.sprig.insertUnlock(form: .bud, date: LocalDate(2026, 11, 22), streak: 3, seen: true)
        try await deps.sprig.insertUnlock(form: .bloom, date: LocalDate(2026, 11, 26), streak: 7, seen: true)
        let vm = GalleryViewModel(deps: deps)
        let running = Task { await vm.run() }
        defer { running.cancel() }
        for _ in 0..<500 where vm.state.cards.count < 2 || vm.state.state.streakDays != 12 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(Set(vm.state.cards.map(\.form)) == [.bud, .bloom])
        #expect(vm.state.state.form == .bloom)
        let content = GalleryContent(s: vm.state, onOpenForm: { _ in })
        #expect(content.words == CollectionWords(headline: "Bloom", day: "Day 12 of your streak", pill: "Thicket\u{00A0}in\u{00A0}2\u{00A0}days", count: "3 of 7 reached"))
        #expect(content.tiles.map(\.status) == [.reached, .reached, .current, .locked, .locked, .locked, .locked])

        try await deps.sprig.update { state in
            var next = state
            next.streakDays = 14
            return next
        }
        try await deps.sprig.insertUnlock(form: .thicket, date: LocalDate(2026, 12, 1), streak: 14)
        for _ in 0..<500 where vm.state.cards.count < 3 || vm.state.state.streakDays != 14 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(vm.state.state.form == .thicket)
        #expect(GalleryContent(s: vm.state, onOpenForm: { _ in }).words.count == "4 of 7 reached")
        // What the sheet for Bloom says, from the stored row.
        let share = FormShare.of(form: .bloom, cards: vm.state.cards, state: vm.state.state)
        #expect(share.sheetLine == "Reached at a 7-day streak")
        #expect(share.content().subline == "Reached 26 November 2026")
    }

    /// The tab inside the reference phone's bars (a 52pt status bar, a 24pt gesture bar), laid
    /// over the capture of day 12. The phone's own status bar and gesture pill, and Sprig caught
    /// mid-wave, are what is left.
    @Test func onTheReferencePhone() throws {
        let capture = try #require(Goldens.shot("collection"), "missing docs/ios/phase0/shots/collection.png")
        let insets = WindowInsets(statusBars: 52, navigationBars: 24)
        try Shot.page("collection_on_phone", width: Double(capture.width) / Goldens.density, height: Double(capture.height) / Goldens.density) {
            CollectionFrame(s: CollectionFixtures.day12).environment(\.windowInsets, insets)
        }
        guard let mine = PageGolden.load(Render.directory.appendingPathComponent("collection_on_phone.png")), let ours = GoldenPixels(mine),
              let theirs = GoldenPixels(capture), let difference = ours.difference(from: theirs) else {
            Issue.record("the render is not the capture's size")
            return
        }
        if let map = difference.map.image { PageGolden.write(map, Render.directory.appendingPathComponent("collection_on_phone_diff.png")) }
        print("phone collection: \(String(format: "%.3f", difference.share * 100))% of pixels apart")
        #expect(difference.share < 0.04)
    }

    /// The sheet for a reached form, as tall as its content, for a person to hold beside
    /// `docs/ios/phase0/shots/collection_share_sheet.png`.
    @Test func theFormSheet() throws {
        let share = FormShare.of(form: .bloom, cards: CollectionFixtures.cards(12), state: SprigState(streakDays: 12))
        var shared = 0
        let pixels = try Shot.page("collection_form_sheet", width: 1080 / Goldens.density, height: nil) {
            FormSheetContent(share: share, onShare: { shared += 1 })
        }
        // The handle area (48), Sprig (180), the three lines, the button (56) and the bottom margin (32).
        let height = Double(pixels.height) / pixels.scale
        #expect(height > 400 && height < 460, "the sheet's content is \(height)pt tall")
        // The handle: 32 × 4 in the muted ink, 22pt from the top, centred.
        #expect(pixels.argb(atX: 1080 / Goldens.density / 2, y: 24) == 0xFF5C_5878)
        #expect(pixels.argb(atX: 1080 / Goldens.density / 2, y: 18) == 0xFFFF_F9F1)
        #expect(shared == 0)
    }
}
