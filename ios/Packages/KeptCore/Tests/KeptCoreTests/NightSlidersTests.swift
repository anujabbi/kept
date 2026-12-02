import Testing
@testable import KeptCore

/// Port of `NightSlidersTest.kt`. The shutdown and phone-back sliders (issue #218): ranges, 15
/// minute steps, and the 12 hour rule.
struct NightSlidersTests {
    @Test func shutdownRunsFrom8PmTo2AmIn15MinuteStepsPastMidnight() {
        #expect(NightSliders.fromAt(0) == 20 * 60)
        #expect(NightSliders.fromAt(1) == 20 * 60 + 15)
        #expect(NightSliders.fromAt(16) == 0)
        #expect(NightSliders.fromAt(NightSliders.fromSteps) == 2 * 60)
        #expect(NightSliders.fromIndex(23 * 60) == 12)
    }

    @Test func phoneBackRunsFrom5AmTo10AmIn15MinuteSteps() {
        #expect(NightSliders.untilAt(0) == 5 * 60)
        #expect(NightSliders.untilAt(NightSliders.untilSteps) == 10 * 60)
        #expect(NightSliders.untilIndex(7 * 60) == 8)
    }

    @Test func aTimeOutsideASliderSitsAtItsNearerEnd() {
        #expect(NightSliders.fromIndex(19 * 60) == 0)
        #expect(NightSliders.fromIndex(3 * 60) == NightSliders.fromSteps)
        #expect(NightSliders.untilIndex(4 * 60) == 0)
        #expect(NightSliders.untilIndex(11 * 60) == NightSliders.untilSteps)
        #expect(NightSliders.fromIndex(20 * 60 + 10) == 1)
    }

    @Test func pickingOneEndNeverLeavesANightLongerThan12Hours() {
        let w = NightSetting(enabled: true, fromMinute: 23 * 60, untilMinute: 10 * 60)
        #expect(NightSliders.pickFrom(w: w, from: 20 * 60) == NightSetting(enabled: true, fromMinute: 20 * 60, untilMinute: 8 * 60))
        #expect(NightSliders.pickFrom(w: w, from: 23 * 60) == NightSetting(enabled: true, fromMinute: 23 * 60, untilMinute: 10 * 60))
        let early = NightSetting(enabled: true, fromMinute: 20 * 60, untilMinute: 7 * 60)
        #expect(NightSliders.pickUntil(w: early, until: 10 * 60) == NightSetting(enabled: true, fromMinute: 22 * 60, untilMinute: 10 * 60))
        for f in 0...NightSliders.fromSteps {
            for u in 0...NightSliders.untilSteps {
                let a = NightSliders.pickUntil(
                    w: NightSliders.pickFrom(w: NightSetting(), from: NightSliders.fromAt(f)), until: NightSliders.untilAt(u)
                )
                #expect(NightWindow.isValid(from: a.fromMinute, until: a.untilMinute), "\(a)")
            }
        }
    }

    @Test func theSentencesFollowTheTimes() {
        #expect(
            NightCopy.shutdownSentence(from: 23 * 60, until: 7 * 60).map(\.0).joined().plain()
                == "From 11:00 pm to 7:00 am, apps stay locked. Phone, messages and maps still work."
        )
        #expect(
            NightCopy.startSentence(from: 0, until: 7 * 60 + 30).map(\.0).joined().plain() == "Apps lock from midnight until 7:30 am."
        )
        #expect(NightCopy.big(0) == "Midnight")
    }
}
