import Testing
@testable import KeptCore

/// Port of `RecapLayoutTest.kt`. The recap's pure rules (spec, Recap; `A5-Recap.dc.html`'s script).
struct RecapLayoutTests {
    private func outcome(
        counted: Bool = false,
        unprotected: Bool = false,
        writtenOff: Bool = false,
        shield: Bool = false,
        done: Int = 1,
        total: Int = 2
    ) -> RecapOutcome {
        RecapOutcome.of(
            counted: counted, unprotected: unprotected, writtenOff: writtenOff, shieldConsumed: shield, habitsDone: done, habitsTotal: total
        )
    }

    /// Kotlin's `RecapProgress.of(...) as RecapProgress.Toward`.
    private func toward(_ streak: Int, grows: Bool) throws -> RecapProgress.Toward {
        let progress = RecapProgress.of(streak: streak, grows: grows)
        guard case .toward(let p) = progress else { throw UnexpectedCase(progress, expected: "RecapProgress.toward") }
        return p
    }

    // Outcome mapping, every row of the outcome table.

    @Test func anUnprotectedDayThatWasAlsoWrittenOffKeepsItsPenalty() {
        #expect(outcome(unprotected: true, writtenOff: true) == .writtenOff)
    }

    @Test func aWrittenOffDayIsWrittenOff() {
        #expect(outcome(writtenOff: true, done: 2) == .writtenOff)
    }

    @Test func anythingElseSlipped() {
        #expect(outcome(done: 1) == .slipped)
        #expect(outcome(done: 0, total: 0) == .slipped)
    }

    @Test func aShieldBeatsTooLate() {
        #expect(outcome(shield: true, done: 2) == .shield)
    }

    @Test func aWrittenOffDayIsNeverShieldEvenOnARecordFromBeforeIssue143() {
        // Older builds could spend the shield on a written-off day; the recap still says so.
        #expect(outcome(writtenOff: true, shield: true) == .writtenOff)
        #expect(outcome(writtenOff: true, shield: true, done: 2) == .writtenOff)
    }

    // Copy, word for word from the table, with real numbers.

    @Test func linesWithTheStreak() {
        #expect(RecapCopy.line(o: .kept, streak: 12, reset: false) == "12 days running.")
        #expect(RecapCopy.line(o: .kept, streak: 1, reset: false) == "1 day running.")
        #expect(RecapCopy.line(o: .shield, streak: 9, reset: false) == "Your weekly shield kept the 9-day streak alive.")
        #expect(
            RecapCopy.line(o: .lockOff, streak: 12, reset: false)
                == "That one is on us. Today does not count, but your 12-day streak is safe."
        )
        #expect(RecapCopy.line(o: .slipped, streak: 0, reset: true) == "Streak reset. Tomorrow is fresh.")
        #expect(RecapCopy.line(o: .tooLate, streak: 0, reset: true) == "Everything got ticked after the give-up time. Streak reset.")
        #expect(
            RecapCopy.line(o: .writtenOff, streak: 0, reset: true)
                == "A fourth break this week. Streak reset, and the shield could not save it."
        )
    }

    @Test func noResetIsClaimedWhenTheStreakWasAlready0Issue16() {
        for o in [RecapOutcome.slipped, .tooLate, .writtenOff] {
            #expect(!RecapCopy.line(o: o, streak: 0, reset: false).contains("Streak reset"), "\(o)")
        }
        #expect(RecapCopy.line(o: .slipped, streak: 0, reset: false) == "Tomorrow is fresh.")
    }

    @Test func lockOffWithNoStreakPromisesNo0DayStreak() {
        #expect(RecapCopy.line(o: .lockOff, streak: 0, reset: false) == "That one is on us. Today does not count.")
    }

    @Test func poses() {
        #expect(RecapOutcome.allCases.map(RecapCopy.pose) == [.cheer, .idle, .idle, .droop, .droop, .droop])
    }

    // Progress card.

    @Test func oneDotPerDayInsideTheSpanWhiteOnceBehind() throws {
        let p = try toward(12, grows: true)
        #expect(p.dots.count == 6)
        #expect(p.dots.map(\.fraction) == (1...6).map { Double($0) / 7 })
        #expect(p.dots.map(\.reached) == [true, true, true, true, true, false])
    }

    @Test func aDayThatReachesAFormStartsTheNewSpanAt0() throws {
        let p = try toward(7, grows: true)
        #expect(p.from == .bloom)
        #expect(p.fromFraction == 0)
        #expect(p.toFraction == 0)
    }

    @Test func oneDayLeftReadsIn1Day() throws {
        let p = try toward(13, grows: true)
        #expect(RecapCopy.nextLine(next: p.to, daysLeft: p.daysLeft) == "Thicket in 1 day")
    }

    @Test func theFinalFormHasNoBar() {
        #expect(RecapProgress.of(streak: 100, grows: true) == .final(form: .celestial))
        #expect(RecapProgress.of(streak: 240, grows: false) == .final(form: .celestial))
        #expect(RecapCopy.finalForm(.celestial) == "Sprig is Celestial, the final form.")
        #expect(throws: Never.self) { try toward(99, grows: true) }
    }

    // Sprig's place.

    @Test func onThe390By844ArtboardSprigIs250dpAtTheDesignsPlace() {
        // Below the crest: 52 hill + 51 stats + 136 card + 16 gap + 84 buttons.
        let kept = RecapSprig.spot(widthDp: 390, heightDp: 844, textBottomDp: 140, belowCrestDp: 339, kept: true)
        #expect(kept == RecapSprig.Spot(crestDp: 352, sprigDp: 250, sprigTopDp: 150, sprigLeftDp: 70))
        let other = RecapSprig.spot(widthDp: 390, heightDp: 844, textBottomDp: 140, belowCrestDp: 339, kept: false)
        #expect(other == RecapSprig.Spot(crestDp: 352, sprigDp: 250, sprigTopDp: 172, sprigLeftDp: 70))
    }

    @Test func sprigKeepsTheDesignsShareAboveTheCrestAtEverySize() {
        for kept in [true, false] {
            for h in stride(from: 500, through: 915, by: 15) {
                let s = RecapSprig.spot(widthDp: 360, heightDp: h, textBottomDp: 145, belowCrestDp: 339, kept: kept)
                let above = s.crestDp - s.sprigTopDp
                let expected = Double(RecapSprig.aboveCrestDp(kept) * s.sprigDp) / Double(RecapSprig.sizeDp)
                #expect(abs(Double(above) - expected) <= 1, "\(kept) \(h)")
                #expect(s.sprigTopDp + s.sprigDp > s.crestDp + 20, "\(kept) \(h): Sprig's bottom is above the crest")
            }
        }
    }

    @Test func sprigIsCentred() {
        let s = RecapSprig.spot(widthDp: 412, heightDp: 915, textBottomDp: 145, belowCrestDp: 339, kept: true)
        #expect(s.sprigLeftDp == (412 - s.sprigDp) / 2)
    }

    @Test func headlineSizes() {
        #expect(RecapSprig.headlineSp(true) == 52)
        #expect(RecapSprig.headlineSp(false) == 40)
    }

    // The kept-day moment.

    @Test func fourteenPetalsAtTheDesignScriptsPlacesColoursAndDelays() {
        let p = RecapMotion.petals
        #expect(p.count == 14)
        #expect(p.map(\.xDp) == [12, 65, 118, 171, 224, 277, 330, 23, 76, 129, 182, 235, 288, 341])
        #expect(p[0].colour == 0xFFFF_8FB0)
        #expect(p[1].colour == 0xFFFF_FFFF)
        #expect(p[4].colour == 0xFFFF_F4C2)
        #expect(p[5].colour == 0xFFFF_8FB0)
        #expect(p.map(\.delayMs) == [0, 400, 800, 100, 500, 900, 200, 600, 1000, 300, 700, 0, 400, 800])
    }

    @Test func petalsFallOnce() throws {
        #expect(RecapMotion.petalsEndMs == 3600)
        let first = RecapMotion.petals[0]
        #expect(try #require(RecapMotion.petalProgress(p: first, ms: 0)) == 0)
        #expect(RecapMotion.petalProgress(p: first, ms: 2601) == nil)
        #expect(RecapMotion.petalProgress(p: RecapMotion.petals[8], ms: 999) == nil)
        #expect(RecapMotion.petals.allSatisfy { RecapMotion.petalProgress(p: $0, ms: RecapMotion.petalsEndMs + 1) == nil })
    }

    @Test func petalOpacityFollowsTheKeyframes() {
        #expect(RecapMotion.petalAlpha(0) == 0)
        #expect(abs(RecapMotion.petalAlpha(0.05) - 0.5) <= 1e-5)
        #expect(RecapMotion.petalAlpha(0.5) == 1)
        #expect(abs(RecapMotion.petalAlpha(0.9) - 0.5) <= 1e-5)
        #expect(RecapMotion.petalAlpha(1) == 0)
    }

    @Test func theKnobPopsTo135AndBackAfter2s() {
        let linear: (Double) -> Double = { $0 }
        #expect(RecapMotion.knobScale(t: RecapMotion.popProgress(1999), ease: linear) == 1)
        #expect(abs(RecapMotion.knobScale(t: RecapMotion.popProgress(2250), ease: linear) - 1.35) <= 1e-5)
        #expect(RecapMotion.knobScale(t: RecapMotion.popProgress(2500), ease: linear) == 1)
    }
}
