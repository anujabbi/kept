import CoreGraphics
import KeptCore
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// "Welcome back." (#319) at 412 × 915 and 360 × 640, font scale 1.0, 1.3 and 2.0. Android has no
/// golden of this screen (its PR shows it on a phone), so each is drawn to `ios_restore_*.png` to
/// look at beside that capture, and what the Android layout guarantees is checked here: no word
/// of the headline is split, Sprig touches no text and is cut by the hill, the list starts under
/// the hill, and both buttons and the note stay on screen above the bottom edge.
@MainActor
struct RestoreScreenshotTests {
    private static let cases: [(String, RestoreFound?)] = [
        ("restore", RestoreFixtures.found), ("restore_full", RestoreFixtures.full), ("restore_bare", RestoreFixtures.bare), ("restore_loading", nil),
    ]

    private func check(_ name: String, _ found: RestoreFound?, fontScale: Double, screen: Screen) throws {
        let at = "\(name) \(Int(screen.widthPoints)) wide at font \(fontScale)"
        let tags = try RestoreRender.draw("\(name)_\(Int(screen.widthPoints))", found, fontScale: fontScale, screen: screen).tags
        let width = screen.widthPoints, height = screen.heightPoints

        // The headline: on the page's text column, and no word of it split.
        let textWidth = width - 2 * RestoreSkyLayout.textSide
        let style = restoreHeadlineStyle(width: textWidth, fontScale: fontScale)
        for word in RestoreCopy.headline.split(separator: " ") {
            #expect(style.width(text: String(word), fontScale: fontScale) <= textWidth, "\(at): \"\(word)\" is split")
        }
        let headline = try tags.frame("restore_headline")
        let line = try tags.frame("restore_body")
        // Half a point either way: the page is laid out on whole pixels, 2.625 to a point.
        #expect(abs(headline.minX - RestoreSkyLayout.textSide) <= 0.5, "\(at)")
        #expect(headline.maxY <= line.minY, "\(at): the line runs into the headline")

        // Sprig: under the words, centred, and cut by the hill about two thirds of the way down.
        let layout = RestoreSkyLayout(screenWidth: width, top: 0, grid: PixelGrid(scale: Shot.scale, fontScale: fontScale))
        let sprig = try tags.frame("restore_sprig")
        #expect(abs(sprig.minY - (line.maxY + RestoreSkyLayout.sprigGap)) <= 1.5, "\(at): Sprig is \(sprig.minY - line.maxY) under the line")
        #expect(abs(sprig.midX - width / 2) <= 0.5, "\(at): Sprig is off centre")
        #expect(abs(sprig.width - RestoreSkyLayout.sprig) <= 0.5, "\(at): Sprig is \(sprig.width) wide")
        let crest = layout.skyHeight - Hill.rise
        #expect(abs(crest - (sprig.minY + RestoreSkyLayout.sprig * RestoreSkyLayout.sprigAboveCrest)) <= 1.5, "\(at): the crest is at \(crest), Sprig from \(sprig.minY)")
        // Its box ends with the sky, so nothing of it shows on the cream under the hill.
        #expect(abs(sprig.maxY - layout.skyHeight) <= 0.5, "\(at): Sprig ends at \(sprig.maxY), the sky at \(layout.skyHeight)")
        #expect(layout.sprigHeight < RestoreSkyLayout.sprig && layout.sprigHeight > RestoreSkyLayout.sprig - 8, "\(at): Sprig is \(layout.sprigHeight) tall")

        // The list starts under the sky.
        if found != nil {
            let group = try tags.frame("restore_found")
            #expect(group.minY >= layout.skyHeight, "\(at): the list starts in the sky")
            #expect(abs(group.minX - 20) <= 0.5 && abs(group.maxX - (width - 20)) <= 0.5, "\(at)")
        } else {
            #expect(!tags.has("restore_found"), "\(at): nothing is listed before it is read")
        }

        // The footer stays put: both buttons and the note are on screen, in order, whatever the list's length.
        let fresh = try tags.frame("restore_start_fresh")
        let keep = try tags.frame("restore_keep")
        let note = try tags.frame("restore_note")
        #expect(fresh.maxY + 10 <= keep.minY + 0.5, "\(at)")
        #expect(keep.maxY + 10 <= note.minY + 0.5, "\(at)")
        #expect(abs(note.maxY - (height - 16)) <= 0.5, "\(at): the note ends \(height - note.maxY) above the bottom edge")
        #expect(fresh.minY > 0, "\(at): the footer is taller than the screen")
    }

    @Test func restore() throws { try check("restore", RestoreFixtures.found, fontScale: 1, screen: .phone) }
    @Test func restoreFont13() throws { try check("restore", RestoreFixtures.found, fontScale: 1.3, screen: .phone) }
    @Test func restoreFont2() throws { try check("restore", RestoreFixtures.found, fontScale: 2, screen: .phone) }
    @Test func restoreFull() throws { try check("restore_full", RestoreFixtures.full, fontScale: 1, screen: .phone) }
    @Test func restoreFullFont2() throws { try check("restore_full", RestoreFixtures.full, fontScale: 2, screen: .phone) }
    @Test func restoreBare() throws { try check("restore_bare", RestoreFixtures.bare, fontScale: 1, screen: .phone) }
    @Test func restoreLoading() throws { try check("restore_loading", nil, fontScale: 1, screen: .phone) }
    @Test func restoreNarrow() throws { try check("restore", RestoreFixtures.found, fontScale: 1, screen: .narrow) }
    @Test func restoreNarrowFont2() throws { try check("restore", RestoreFixtures.found, fontScale: 2, screen: .narrow) }
    @Test func restoreFullNarrowFont2() throws { try check("restore_full", RestoreFixtures.full, fontScale: 2, screen: .narrow) }

    /// The words of the list: none, one and many, as Android writes them.
    @Test func theListSaysWhatCameBack() {
        #expect(RestoreCopy.habits(0) == "No habits")
        #expect(RestoreCopy.habits(1) == "1 habit")
        #expect(RestoreCopy.streak(0) == "No streak right now")
        #expect(RestoreCopy.sprigs(0) == nil)
        #expect(RestoreCopy.sprigs(1) == "and 1 Sprig in your collection")
    }
}
