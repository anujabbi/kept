// Port of feature/celebration/MomentShots.kt.

import CoreGraphics
import KeptCore
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// Every form Sprig can evolve into.
let evolvedForms = SprigForm.allCases.filter { $0.streakThreshold > 0 }

/// The streak at which `form` is reached, as the gallery entry records it.
func reachedAt(_ form: SprigForm) -> Int { form.streakThreshold }

/// "MONDAY"-style case names in lower case, as the goldens are named: "thicket".
func goldenName(_ form: SprigForm) -> String { form.displayName.lowercased() }

/// An "Sprig evolves" golden: its name in `app/src/test/screenshots`, and how `MomentShots.kt` took it.
struct EvolveShot: Sendable, CustomTestStringConvertible {
    let golden: String
    let form: SprigForm
    let daysKept: Int
    let fontScale: Double
    /// Nil for the still goldens, which are taken with reduce motion on.
    var frozenAtMs: Int?
    /// The most pixels that may be apart from the golden once a shift of a few pixels is allowed
    /// for (`GoldenPixels.shareApart`).
    var limit = 0.002

    var testDescription: String { golden }

    /// `evolve(form, fontScale)` for one screen size; `prefix` names it in the golden.
    static func evolve(_ form: SprigForm, _ fontScale: Double, prefix: String = "", limit: Double = 0.002) -> EvolveShot {
        EvolveShot(
            golden: "evolve\(prefix)_\(goldenName(form))_font\(fontScale == 1 ? "1.0" : "2.0")", form: form, daysKept: reachedAt(form),
            fontScale: fontScale, limit: limit
        )
    }
}

/// "Sprig evolves" drawn as an Android screenshot test draws it, and where its tagged views came out.
@MainActor
struct EvolveRender {
    let tags: Tags
    let image: CGImage

    static func draw(
        _ name: String, form: SprigForm, daysKept: Int, fontScale: Double = 1, screen: Screen = .phone, frozenAtMs: Int? = nil, reduceMotion: Bool = true
    ) throws -> EvolveRender {
        let tags = Tags()
        try Shot.page(name, fontScale: fontScale, width: screen.widthPoints, height: screen.heightPoints) {
            KeptTheme(reduceMotion: reduceMotion) {
                SprigEvolvesContent(form: form, daysKept: daysKept, onShare: {}, onCarryOn: {}, frozenAtMs: frozenAtMs)
            }
            .recording(tags)
        }
        let source = try #require(CGImageSourceCreateWithURL(Render.directory.appendingPathComponent("\(name).png") as CFURL, nil))
        return EvolveRender(tags: tags, image: try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)))
    }

    /// Draws `shot`, lays it beside its golden in `$KEPT_RENDER_DIR`, and holds it to the golden.
    static func check(_ shot: EvolveShot, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let golden = try #require(Goldens.golden(shot.golden), "missing golden \(shot.golden)")
        let render = try draw(
            "ios_\(shot.golden)", form: shot.form, daysKept: shot.daysKept, fontScale: shot.fontScale, screen: Screen(width: golden.width, height: golden.height),
            frozenAtMs: shot.frozenAtMs, reduceMotion: shot.frozenAtMs == nil
        )
        let difference = try await GoldenDifference.between(shot.golden, golden: golden, render: render.image)
        #expect(
            difference.apart < shot.limit,
            "\(shot.golden): \(difference.apart * 100)% of pixels differ from the Android golden beyond a \(GoldenPixels.shift)px shift",
            sourceLocation: sourceLocation
        )
    }
}

/// No headline splits inside a word, at font 1.0, 1.3 and 2.0, for every form: each word is no
/// wider than the headline's column in the size it is drawn at, and the drawn headline keeps to
/// that column. The Android check also covers the "Promise kept" headline, which is KeptUI's.
@MainActor
func assertEvolveHeadlinesKeepWordsWhole(screen: Screen, sourceLocation: SourceLocation = #_sourceLocation) throws {
    let column = Double(Int(screen.widthPoints) - 56)
    for f in [1.0, 1.3, 2.0] {
        for form in evolvedForms {
            let headline = EvolveCopy.headline(form)
            let style = evolveHeadlineStyle(headline, width: column, fontScale: f)
            for word in headline.split(separator: " ") {
                let width = style.width(text: String(word), fontScale: f)
                #expect(width <= column, "evolve \(form) at font \(f): \"\(word)\" is \(width)pt in \(column)pt", sourceLocation: sourceLocation)
            }
            let tags = Tags.layout(fontScale: f, screen: screen) { SprigEvolvesContent(form: form, daysKept: reachedAt(form), onShare: {}, onCarryOn: {}) }
            #expect(try tags.frame("evolve_headline", sourceLocation: sourceLocation).width <= column + 0.5, "evolve \(form) at font \(f)", sourceLocation: sourceLocation)
        }
    }
}
