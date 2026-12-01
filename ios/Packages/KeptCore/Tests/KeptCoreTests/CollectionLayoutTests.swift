import Testing
@testable import KeptCore

/// Port of `CollectionLayoutTest.kt`. The Sprig tab's rules (spec, Collection; `A6-Collection`).
struct CollectionLayoutTests {
    private func statuses(_ gallery: [SprigForm], _ current: SprigForm) -> [FormStatus] {
        CollectionForms.tiles(gallery: gallery, current: current).map(\.status)
    }

    @Test func allSevenFormsAlwaysShowInOrder() {
        #expect(CollectionForms.tiles(gallery: [], current: .sprig).map(\.form) == SprigForm.allCases)
    }

    @Test func day0SprigIsCurrentAndTheOnlyFormReached() {
        #expect(statuses([], .sprig) == [FormStatus.current] + Array(repeating: FormStatus.locked, count: 6))
        #expect(CollectionForms.reachedCount(gallery: [], current: .sprig) == 1)
    }

    @Test func day100AllSevenReachedCelestialCurrent() {
        let gallery: [SprigForm] = [.bud, .bloom, .thicket, .grove, .ancient, .celestial]
        #expect(statuses(gallery, .celestial) == Array(repeating: FormStatus.reached, count: 6) + [FormStatus.current])
        #expect(CollectionForms.reachedCount(gallery: gallery, current: .celestial) == 7)
    }

    @Test func aFormReachedBeforeAStreakResetStaysReached() {
        let gallery: [SprigForm] = [.bud, .bloom, .thicket, .grove]
        let s = statuses(gallery, .sprig)
        #expect(s[0] == .current)
        #expect(Array(s[1..<5]) == Array(repeating: FormStatus.reached, count: 4))
        #expect(Array(s[5..<7]) == [.locked, .locked])
        #expect(CollectionForms.reachedCount(gallery: gallery, current: .sprig) == 5)
    }

    @Test func formsBelowTheCurrentOneCountAsReachedEvenWithNoGalleryEntry() {
        #expect(CollectionForms.reachedCount(gallery: [], current: .bloom) == 3)
    }

    @Test func notesYouAreHereReachedDayN() {
        let tiles = CollectionForms.tiles(gallery: [.bud, .bloom], current: .bloom)
        #expect(
            tiles.map(CollectionCopy.note)
                == ["Reached", "Reached", "You are here", "Day 14", "Day 30", "Day 60", "Day 100"]
        )
    }

    @Test func pillNextFormAndDaysLeftFinalFormAtCelestial() {
        func pill(_ n: Int) -> String { CollectionCopy.nextPill(n).replacingOccurrences(of: "\u{00A0}", with: " ") }
        #expect(pill(12) == "Thicket in 2 days")
        #expect(pill(0) == "Bud in 3 days")
        #expect(pill(2) == "Bud in 1 day")
        #expect(pill(3) == "Bloom in 4 days")
        #expect(pill(99) == "Celestial in 1 day")
        #expect(pill(100) == "Final form")
        #expect(pill(365) == "Final form")
    }

    @Test func thePillNeverHasABreakableSpace() {
        for n in [0, 2, 12, 99] { #expect(!CollectionCopy.nextPill(n).contains(" ")) }
    }

    @Test func widthsTheDesigns200dpSprigFrom412dpSprigGivesWayFirstOnNarrowScreens() {
        #expect(CollectionSprig.widths(412) == CollectionSprig.Widths(textDp: 180, sprigDp: 200))
        #expect(CollectionSprig.widths(390) == CollectionSprig.Widths(textDp: 180, sprigDp: 178))
        #expect(CollectionSprig.widths(360) == CollectionSprig.Widths(textDp: 178, sprigDp: 150))
        #expect(CollectionSprig.widths(320) == CollectionSprig.Widths(textDp: 138, sprigDp: 150))
    }

    @Test func theHeadlineColumnAndSprigNeverTouch() {
        for w in 320...600 {
            let x = CollectionSprig.widths(w)
            let textEnd = CollectionSprig.textSideDp + x.textDp
            let sprigStart = w - CollectionSprig.sprigEndDp - x.sprigDp
            #expect(textEnd + CollectionSprig.gapDp <= sprigStart, "at \(w): text ends \(textEnd), Sprig starts \(sprigStart)")
        }
    }

    @Test func crestTheDesigns252LowerWhenTheHeadlineBlockGrows() {
        #expect(CollectionSprig.crestDp(150) == 252)
        #expect(CollectionSprig.crestDp(240) == 252)
        #expect(CollectionSprig.crestDp(300) == 312)
    }

    @Test func sprigsBottomGoesUnderTheHillAtBothLowerCornersAtEveryWidth() {
        for w in 320...600 {
            for crest in [252, 312] {
                let x = CollectionSprig.widths(w)
                let top = CollectionSprig.sprigTopDp(crestDp: crest, sprigDp: x.sprigDp, screenDp: w)
                let bottom = top + x.sprigDp
                let right = Double(w - CollectionSprig.sprigEndDp)
                for edge in [right - Double(x.sprigDp), right] {
                    let hill = CollectionSprig.hillDp(crestDp: crest, screenDp: w, x: edge)
                    #expect(Double(bottom) >= hill + 1, "at \(w), crest \(crest): bottom \(bottom) vs hill \(hill) at \(edge)")
                }
                #expect(bottom >= crest + CollectionSprig.sprigBelowCrestDp, "at \(w): Sprig's bottom is not under the crest")
                #expect(top < crest, "at \(w): Sprig's top is under the crest")
            }
        }
    }

    @Test func theHillIsTheFoundationsEllipse() {
        #expect(abs(CollectionSprig.hillDp(crestDp: 252, screenDp: 412, x: 206) - 252) <= 0.001)
        #expect(abs(CollectionSprig.hillDp(crestDp: 252, screenDp: 412, x: -60) - 300) <= 0.001)
        #expect(abs(CollectionSprig.hillDp(crestDp: 252, screenDp: 412, x: 472) - 300) <= 0.001)
    }
}
