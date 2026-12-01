import Testing
@testable import KeptCore

/// Port of `MomentsTest.kt`. The two moments' rules, copy and motion (`A16-Celebrate`,
/// `A17-Evolve`, issue #130).
struct MomentsTests {
    private let today = "2026-11-25"
    private let yesterday = "2026-11-24"

    @Test func theMomentIsDueInKEPTOnlyForTodayOnceAndOnlyForADayThatCounts() {
        #expect(MomentRules.dueInKept(pendingDate: today, shownDate: nil, today: today, allDoneOnTime: true))
        #expect(MomentRules.dueInKept(pendingDate: today, shownDate: yesterday, today: today, allDoneOnTime: true))
        #expect(
            !MomentRules.dueInKept(pendingDate: today, shownDate: today, today: today, allDoneOnTime: true),
            "already played today (KEPT or the lock screen)"
        )
        #expect(
            !MomentRules.dueInKept(pendingDate: yesterday, shownDate: nil, today: today, allDoneOnTime: true),
            "yesterday's leftover is stale"
        )
        #expect(!MomentRules.dueInKept(pendingDate: nil, shownDate: nil, today: today, allDoneOnTime: true), "nothing pending")
        #expect(
            !MomentRules.dueInKept(pendingDate: today, shownDate: nil, today: today, allDoneOnTime: false),
            "undone since, or finished late"
        )
    }

    @Test func aFinishedDayLeavesTheMomentPendingForKEPTOnlyWhenNothingElsePlayedIt() {
        #expect(MomentRules.pendingAfterFinish(shownHere: false, shownDate: nil, today: today) == today)
        #expect(MomentRules.pendingAfterFinish(shownHere: false, shownDate: yesterday, today: today) == today)
        #expect(MomentRules.pendingAfterFinish(shownHere: true, shownDate: nil, today: today) == nil, "the lock screen plays it itself")
        #expect(MomentRules.pendingAfterFinish(shownHere: false, shownDate: today, today: today) == nil, "already played today")
    }

    @Test func onlyADayFinishedInTimeCounts() {
        #expect(MomentRules.finishedInTime(allDoneNow: true, beforeDue: true))
        #expect(!MomentRules.finishedInTime(allDoneNow: true, beforeDue: false), "finished after the give-up time")
        #expect(!MomentRules.finishedInTime(allDoneNow: false, beforeDue: true), "habits left")
    }

    @Test func evolveCopyForEveryForm() {
        #expect(EvolveCopy.kept(14) == "14 days kept")
        #expect(EvolveCopy.headline(.thicket) == "Sprig is now Thicket")
        let lines: [(SprigForm, String)] = [
            (.bud, "New outfit: a red scarf. Next up is Bloom, at day 7."),
            (.bloom, "New outfit: a yellow cardigan. Next up is Thicket, at day 14."),
            (.thicket, "New outfit: a scarf and a cardigan. Next up is Grove, at day 30."),
            (.grove, "New outfit: a leaf crown. Next up is Ancient, at day 60."),
            (.ancient, "New outfit: round glasses and a beard. Next up is Celestial, at day 100."),
            (.celestial, "New outfit: a starry cape and a halo."),
        ]
        for (form, line) in lines { #expect(EvolveCopy.line(form) == line, "\(form)") }
        #expect(!EvolveCopy.line(.celestial).contains("Next up"), "the final form has no Next up")
        #expect(EvolveCopy.share == "Share")
        #expect(EvolveCopy.carryOn == "Carry on")
    }

    @Test func eighteenPetalsFromTheMomentsScript() {
        let p = MomentMotion.shower.petals
        #expect(p.count == 18)
        #expect(p[0].xDp == 8)
        #expect(p[1].xDp == 55)
        #expect(p[17].xDp == Double(8 + (17 * 47) % 370))
        #expect(p[0].delayMs == 0)
        #expect(p[5].delayMs == ((5 * 29) % 13) * 100)
        #expect(p[0].colour == 0xFFFF_8FB0)
        #expect(p[6].colour == 0xFFFF_FFFF)
        #expect(p.map(\.delayMs).max() == 1200)
        #expect(MomentMotion.shower.endMs == 4000)
        #expect(MomentMotion.endMs == 4000)
        // `petalFall`: 0 → 1 by 10%, 1 to 85%, then 0.
        #expect(abs(MomentMotion.shower.alpha(0.05) - 0.5) <= 1e-5)
        #expect(abs(MomentMotion.shower.alpha(0.85) - 1) <= 1e-5)
        #expect(abs(MomentMotion.shower.alpha(0.925) - 0.5) <= 1e-4)
    }

    @Test func theRecapKeepsItsOwnPetals() {
        let r = RecapMotion.shower
        #expect(r.petals.count == 14)
        #expect(r.durationMs == 2600)
        #expect(r.fallDp == 380)
        #expect(r.alpha(0.8) == 1)
    }

    @Test func popAndRingKeyframes() {
        #expect(MomentMotion.popProgress(150) == 0)
        #expect(abs(MomentMotion.popProgress(500) - 0.5) <= 1e-6)
        #expect(MomentMotion.popProgress(850) == 1)
        let start = MomentMotion.pop(0)
        #expect(start.yDp == 120)
        #expect(start.scale == 0.6)
        #expect(start.alpha == 0)
        let end = MomentMotion.pop(1)
        #expect(end.yDp == 0)
        #expect(end.scale == 1)
        #expect(end.alpha == 1)
        #expect(MomentMotion.pop(1.2).alpha == 1, "overshoot never makes it more than opaque")

        #expect(MomentMotion.ringProgress(500) == 0)
        #expect(MomentMotion.ringProgress(1900) == 1)
        #expect(abs(MomentMotion.ringScale(0) - 0.4) <= 1e-6)
        #expect(abs(MomentMotion.ringScale(1) - 1.6) <= 1e-6)
        #expect(abs(MomentMotion.ringAlpha(0) - 0.9) <= 1e-6)
        #expect(MomentMotion.ringAlpha(1) == 0, "the ring ends invisible")
    }

    @Test func sprigKeepsTheDesignSizeWhenItFitsAndShrinksOnAShortScreen() {
        #expect(MomentFit.sprigDp(designDp: 260, heightDp: 915, restDp: 300, widthDp: 356) == 260)
        #expect(MomentFit.sprigDp(designDp: 260, heightDp: 640, restDp: 440, widthDp: 304) == 200)
        #expect(MomentFit.sprigDp(designDp: 260, heightDp: 640, restDp: 600, widthDp: 304) == 110, "never under the interactive size")
        #expect(MomentFit.sprigDp(designDp: 280, heightDp: 915, restDp: 300, widthDp: 252) == 252, "never wider than the column")
    }

    @Test func theLockScreenStandsTheMomentInOnceOnlyWhileItCanStillPlay() {
        #expect(MomentRules.lockStandsIn(remaining: 1, shownDate: nil, standInDate: nil, today: today))
        #expect(!MomentRules.lockStandsIn(remaining: 2, shownDate: nil, standInDate: nil, today: today), "not the last habit")
        #expect(!MomentRules.lockStandsIn(remaining: 1, shownDate: today, standInDate: nil, today: today), "already played today")
        #expect(!MomentRules.lockStandsIn(remaining: 1, shownDate: nil, standInDate: today, today: today), "already stood in today")
        #expect(
            MomentRules.lockStandsIn(remaining: 1, shownDate: yesterday, standInDate: yesterday, today: today),
            "yesterday's stand-in does not count"
        )
    }

    @Test func theClaimedMomentGoesUpOnTheLockScreenUnlessCarriedOnAlready() {
        #expect(MomentRules.lockRaisesAfterClaim(claimed: true, carriedOnDate: nil, today: today))
        #expect(MomentRules.lockRaisesAfterClaim(claimed: true, carriedOnDate: yesterday, today: today))
        #expect(!MomentRules.lockRaisesAfterClaim(claimed: false, carriedOnDate: nil, today: today))
        #expect(!MomentRules.lockRaisesAfterClaim(claimed: true, carriedOnDate: today, today: today))
    }
}
