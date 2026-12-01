// Port of feature/gallery/CollectionNarrowScreenTest.kt.

import Testing
@testable import KeptFeatures

/// The Sprig tab in Daybreak (`A6-Collection.dc.html`) at 360 × 640 pt, font scale 1.0 and 2.0, at
/// day 0, day 12 and day 100, plus the page scrolled to its end, each laid over its golden
/// `app/src/test/screenshots/collection_360_*`. Also checks every state fits (see `CollectionShots.everyStateFits`).
@MainActor
struct CollectionNarrowScreenTests {
    private func shots() throws -> CollectionShots { try CollectionShots("_360") }

    @Test func day0() throws { try shots().shot("day0", CollectionFixtures.day0, 1) }
    @Test func day12() throws { try shots().shot("day12", CollectionFixtures.day12, 1) }
    @Test func day12Font2() throws { try shots().shot("day12", CollectionFixtures.day12, 2) }
    @Test func day100() throws { try shots().shot("day100", CollectionFixtures.day100, 1) }
    @Test func day100Font2() throws { try shots().shot("day100", CollectionFixtures.day100, 2) }
    @Test func day12End() throws { try shots().scrolledShot("day12", CollectionFixtures.day12, 1) }
    @Test func day12EndFont2() throws { try shots().scrolledShot("day12", CollectionFixtures.day12, 2) }

    @Test func everyStateFits() throws { try shots().everyStateFits() }
}
