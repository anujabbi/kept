import KeptCore
import SwiftUI
import Testing
@testable import KeptUI

/// The share card, rendered off screen to PNGs (in `$KEPT_RENDER_DIR`) and held to the two Android
/// goldens, which are drawn without the display face.
@MainActor
struct ShareCardRenderTests {
    static let recapKept = ShareCard.Content(spec: SprigSpec(form: .bloom, pose: .cheer), headline: "Day 9 kept", subline: "3 of 3 habits")
    static let celestial = ShareCard.Content(
        spec: SprigSpec(form: .celestial, pose: .cheer), headline: ShareCard.formHeadline(form: .celestial, streak: 100), subline: "100 days kept"
    )

    @Test func headlines() {
        #expect(ShareCard.formHeadline(form: .sprig, streak: 4) == "Day 4 with Sprig")
        #expect(ShareCard.formHeadline(form: .celestial, streak: 100) == "Sprig became Celestial")
        #expect(Self.recapKept.footer == "KEPT · Keep Every Promise Today")
    }

    /// As the app shares it: the display face, 1080 × 1350.
    @Test func cardsInTheDisplayFace() throws {
        for (name, content) in [("recap-kept", Self.recapKept), ("celestial", Self.celestial)] {
            let image = try #require(ShareCard.render(content: content, face: .displayExtrabold))
            #expect(image.width == ShareCard.width)
            #expect(image.height == ShareCard.height)
            try Render.png(Image(decorative: image, scale: 1), width: 1080, scale: 1, name: "share-card-\(name)")
        }
    }

    /// The goldens are the card without a face (the system's bold), shown 360dp wide. Everything
    /// above the words is the same drawing on both systems; the words are each system's own bold.
    @Test func cardsMatchTheAndroidGoldensAboveTheWords() throws {
        var rows: [Comparison] = []
        for (name, content) in [("recap_kept", Self.recapKept), ("celestial", Self.celestial)] {
            let golden = try #require(Goldens.golden("share_card_\(name)"), "missing golden share_card_\(name)")
            let card = try #require(ShareCard.render(content: content))
            #expect(card.width == 1080 && card.height == 1350)
            // Scaled to the golden's 945 × 1181 the way Android showed it.
            let mine = try #require(ImageRenderer.image(
                Image(decorative: card, scale: 1).resizable().interpolation(.medium).frame(width: 360, height: 450), scale: Goldens.density
            ))
            let top = CGRect(x: 0, y: 0, width: 945, height: 790)
            let theirs = try #require(golden.cropping(to: top).flatMap { GoldenPixels($0) })
            let ours = try #require(mine.cropping(to: top).flatMap { GoldenPixels($0) })
            let difference = try #require(ours.difference(from: theirs))
            #expect(difference.share < 0.004, "\(name): \(difference.share * 100)% of the pixels above the words differ from the Android golden")
            // The whole card, words included, for the eye. 450dp is 1181.25 pixels: one row apart.
            let all = CGRect(x: 0, y: 0, width: 945, height: 1181)
            let allTheirs = try #require(golden.cropping(to: all).flatMap { GoldenPixels($0) })
            let whole = try #require(mine.cropping(to: all).flatMap { GoldenPixels($0) }?.difference(from: allTheirs))
            rows.append(Comparison(name: "share_card_\(name)", android: golden, ios: mine, map: whole.map.image, share: whole.share))
        }
        let sheet = VStack(alignment: .leading, spacing: 10) {
            ForEach(rows, id: \.name) { ComparisonRow(comparison: $0, width: 300) }
        }
        .padding(12)
        .background(DaybreakColors.cream)
        try Render.png(sheet, width: 3 * 308 + 24, scale: 1.5, name: "share-card-vs-android")
    }

    /// The file and the text the share sheet gets, and the analytics event that goes with them.
    @Test func shareWritesAPngAndReportsIt() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kept-share-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        var events: [String] = []
        let shared = try ShareCard.share(content: Self.recapKept, capture: { events.append($0) }, directory: folder)
        #expect(shared.text == "Day 9 kept · 3 of 3 habits")
        #expect(shared.file.pathExtension == "png")
        #expect(shared.file.lastPathComponent.hasPrefix("kept_"))
        #expect(events == ["share_card_generated"])
        let image = try #require(CGImageSourceCreateWithURL(shared.file as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
        #expect(image.width == 1080 && image.height == 1350)
    }
}
