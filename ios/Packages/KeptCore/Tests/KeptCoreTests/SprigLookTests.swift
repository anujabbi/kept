import Testing
@testable import KeptCore

/// Port of `SprigLookTest.kt`.
struct SprigLookTests {
    @Test func eachFormHasTheSpecStageAndOutfit() {
        let expected: [SprigForm: (Int, SprigOutfit)] = [
            .sprig: (0, .none),
            .bud: (1, .scarf),
            .bloom: (3, .sweater),
            .thicket: (3, .both),
            .grove: (3, .crown),
            .ancient: (3, .sage),
            .celestial: (3, .star),
        ]
        #expect(Set(expected.keys) == Set(SprigForm.allCases), "every form is covered")
        for (form, look) in expected {
            #expect(SprigLook.stage(form) == look.0, "\(form) stage")
            #expect(SprigLook.outfit(form) == look.1, "\(form) outfit")
        }
    }

    @Test func allDoneCheers() {
        #expect(SprigLook.pose(allDone: true) == .cheer)
    }

    @Test func wiltedDroops() {
        #expect(SprigLook.pose(wilted: true) == .droop)
    }

    @Test func wiltedBeatsAllDone() {
        #expect(SprigLook.pose(wilted: true, allDone: true) == .droop)
    }

    @Test func otherwiseIdle() {
        #expect(SprigLook.pose() == .idle)
    }

    @Test func talkBackReadsFormAndMood() {
        #expect(SprigLook.contentDescription(form: .bloom, pose: .cheer) == "Sprig, Bloom, cheering")
        #expect(SprigLook.contentDescription(form: .sprig, pose: .sleep) == "Sprig, Sprig, asleep")
        #expect(SprigLook.contentDescription(form: .grove, pose: .droop, wilted: true) == "Sprig, Grove, wilting")
    }
}
