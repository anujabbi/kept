import SwiftUI
import Testing
@testable import KeptUI

struct SkyRampTests {
    @Test func homeIndexForTwoHabits() {
        #expect(SkyRamp.homeIndex(done: 0, total: 2) == 0)
        #expect(SkyRamp.homeIndex(done: 1, total: 2) == 3)
        #expect(SkyRamp.homeIndex(done: 2, total: 2) == 6)
    }

    @Test func homeIndexForSixHabitsStepsThroughTheWholeRamp() {
        #expect((0...6).map { SkyRamp.homeIndex(done: $0, total: 6) } == Array(0...6))
    }

    @Test func homeIndexRoundsHalfUpLikeTheDesign() {
        // 1/4 × 6 = 1.5 → 2, 3/4 × 6 = 4.5 → 5
        #expect((0...4).map { SkyRamp.homeIndex(done: $0, total: 4) } == [0, 2, 3, 5, 6])
        // 1/3 × 6 = 2, 2/3 × 6 = 4
        #expect((0...3).map { SkyRamp.homeIndex(done: $0, total: 3) } == [0, 2, 4, 6])
    }

    @Test func homeSkyColoursComeFromTheRamp() {
        #expect(SkyRamp.homeSky(done: 0, total: 3) == Sky.night)
        #expect(SkyRamp.homeSky(done: 3, total: 3) == Sky.gold)
        #expect(SkyRamp.homeSky(done: 5, total: 6) == Sky.dawn)
    }

    @Test func noHabitsOrBadCountsStayOnNight() {
        #expect(SkyRamp.homeIndex(done: 0, total: 0) == 0)
        #expect(SkyRamp.homeIndex(done: -1, total: 3) == 0)
        #expect(SkyRamp.homeIndex(done: 9, total: 3) == 6)
    }

    @Test func lockIndexUsesFiveSteps() {
        #expect((0...4).map { SkyRamp.lockIndex(done: $0, total: 4) } == [0, 1, 2, 3, 4])
        #expect((0...2).map { SkyRamp.lockIndex(done: $0, total: 2) } == [0, 2, 4])
    }

    @Test func lockSkyIsGoldOnlyWhenEverythingIsDone() {
        #expect(SkyRamp.lockSky(done: 1, total: 2) == Sky.lockRamp[2])
        #expect(SkyRamp.lockSky(done: 2, total: 2) == Sky.gold)
        #expect(SkyRamp.lockSky(done: 0, total: 0) == Sky.night)
    }

    @Test func homeTextIsLightBelowTheHalfwayPointOfTheRamp() {
        #expect((0...6).map { SkyRamp.homeTextIsLight(done: $0, total: 6) } == [true, true, true, false, false, false, false])
        #expect(SkyRamp.homeTextIsLight(done: 0, total: 2))
        #expect(!SkyRamp.homeTextIsLight(done: 1, total: 2))
    }

    @Test func lockTextIsLightUntilTheGoldSky() {
        #expect(SkyRamp.lockTextIsLight(done: 0, total: 3))
        #expect(SkyRamp.lockTextIsLight(done: 2, total: 3))
        #expect(!SkyRamp.lockTextIsLight(done: 3, total: 3))
    }

    @Test func textColourForLightAndDarkContent() {
        #expect(SkyRamp.textOn(true) == DaybreakColors.skyTextLight)
        #expect(SkyRamp.textOn(false) == DaybreakColors.ink)
    }

    @Test func luminanceRuleAgreesWithTheHomeRampAtEveryStep() {
        for (i, sky) in Sky.progressRamp.enumerated() {
            #expect(SkyRamp.prefersLightContent(sky) == (i < 3), "ramp index \(i)")
        }
    }

    @Test func nightLockAndEvolveSkiesGetLightContentTheRestDark() {
        for sky in Sky.lockRamp { #expect(SkyRamp.prefersLightContent(sky)) }
        #expect(SkyRamp.prefersLightContent(Sky.lockGround))
        for sky in [Sky.gold, Sky.dawn, Sky.overcast, Sky.tide, Sky.lilac, Sky.recapLockOff, Sky.recapTooLate, DaybreakColors.cream] {
            #expect(!SkyRamp.prefersLightContent(sky), "\(sky)")
        }
    }

    /// Not on Android, where the platform computes it: the luminance the rule rests on.
    @Test func luminanceIsTheRelativeLuminanceOfTheColour() {
        #expect(abs(SkyRamp.luminance(Color(rgb: 0x000000))) < 1e-6)
        #expect(abs(SkyRamp.luminance(Color(rgb: 0xFFFFFF)) - 1) < 1e-4)
        // #6E5590 and #B57F98, either side of the 0.2 cut.
        #expect(abs(SkyRamp.luminance(Color(rgb: 0x6E5590)) - 0.1182) < 0.001)
        #expect(abs(SkyRamp.luminance(Color(rgb: 0xB57F98)) - 0.2727) < 0.001)
    }
}
