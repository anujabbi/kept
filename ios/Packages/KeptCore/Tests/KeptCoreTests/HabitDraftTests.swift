import Testing
@testable import KeptCore

/// Port of `HabitDraftTest` in `HabitDraftTest.kt`. What a daily habit saves and how its amount
/// reads (spec "Habits"; issues #134, #218).
struct HabitDraftTests {
    private let nb = HabitsCopy.nbsp
    private func plain(_ s: String) -> String { s.replacingOccurrences(of: String(nb), with: " ") }

    @Test func onceADayForOneTime() {
        #expect(HabitDraft.amount(target: 1, unit: HabitDraft.times) == "Once a day")
        #expect(plain(HabitDraft.amount(target: 2, unit: HabitDraft.times)) == "2 times")
        #expect(HabitDraft.amount(target: 1, unit: HabitDraft.checkIn) == "Once a day")
        #expect(plain(HabitDraft.amount(target: 1, unit: HabitDraft.pages)) == "1 page")
        #expect(plain(HabitDraft.amount(target: 1, unit: HabitDraft.glasses)) == "1 glass")
        #expect(plain(HabitDraft.amount(target: 8, unit: HabitDraft.glasses)) == "8 glasses")
        #expect(HabitDraft.amount(target: 30, unit: HabitDraft.min) == "30\(nb)min", "amounts never wrap")
    }

    @Test func aPhotoHabitIsSavedAsOnePhoto() {
        let d = HabitDraft(title: "Tidy room", target: 30, unit: HabitDraft.min, photo: true)
        #expect(d.proof == .photo)
        #expect(d.savedTarget == 1)
        #expect(d.savedUnit == "photo")
        var manual = d
        manual.photo = false
        #expect(manual.proof == .manual)
    }

    @Test func yourPromisesCardsReadTheAmount() {
        #expect(plain(PromiseListCopy.habitAmount(photo: false, target: 30, unit: HabitDraft.min)) == "30 min")
        #expect(plain(PromiseListCopy.habitAmount(photo: false, target: 10, unit: HabitDraft.pages)) == "10 pages")
        #expect(PromiseListCopy.habitAmount(photo: false, target: 1, unit: HabitDraft.times) == "Once a day")
        #expect(PromiseListCopy.habitAmount(photo: true, target: 1, unit: "photo") == "Photo check-in")
        #expect(PromiseListCopy.habitAmount(photo: false, target: 1, unit: HabitDraft.checkIn) == "Tap when done")
        #expect(plain(PromiseListCopy.goalAmount(title: "Call grandma", target: 1, unit: HabitDraft.times)) == "1 time")
        #expect(PromiseListCopy.goalAmount(title: "Tidy room", target: nil, unit: nil) == "Photo check-in")
        #expect(PromiseListCopy.goalAmount(title: "Swim", target: nil, unit: nil) == "Tap when done")
    }
}

/// Port of `HabitIconRulesTest` in `HabitDraftTest.kt`. The habit icon is chosen from its name
/// (spec, Habits; issue #134).
struct HabitIconRulesTests {
    @Test func theDesignHabitsGetTheDesignIcons() {
        // A8-Habits: run, book, music, cap, broom.
        #expect(HabitIconRules.forName("Exercise") == "run")
        #expect(HabitIconRules.forName("Read") == "book")
        #expect(HabitIconRules.forName("Practice guitar") == "music")
        #expect(HabitIconRules.forName("Practice") == "music")
        #expect(HabitIconRules.forName("Study") == "study")
        #expect(HabitIconRules.forName("Tidy room") == "tidy")
    }

    @Test func aSleepLikeNameStillGetsTheMoon() {
        #expect(HabitIconRules.forName("Bedtime routine") == "sleep")
        #expect(HabitIconRules.forName("Nap") == "sleep")
    }

    @Test func keywordsMatchTheStartOfAnyWordIgnoringCase() {
        #expect(HabitIconRules.forName("Reading") == "book")
        #expect(HabitIconRules.forName("Go for a RUN") == "run")
        #expect(HabitIconRules.forName("Walk the dog") == "run")
        #expect(HabitIconRules.forName("Drink water") == "water")
        #expect(HabitIconRules.forName("20 push-ups") == "gym")
        #expect(HabitIconRules.forName("Meditate") == "calm")
        #expect(HabitIconRules.forName("Draw something") == "art")
        #expect(HabitIconRules.forName("Homework") == "study")
        #expect(HabitIconRules.forName("Piano") == "music")
        #expect(HabitIconRules.forName("Journal") == "write")
    }

    @Test func activitiesBeatTheRoomTheyHappenIn() {
        #expect(HabitIconRules.forName("Read in my room") == "book")
        #expect(HabitIconRules.forName("Make my bed") == "tidy")
        #expect(HabitIconRules.forName("Bedtime by 10") == "sleep")
    }

    @Test func anUnknownNameGetsThePencil() {
        #expect(HabitIconRules.fallback == "write")
        #expect(HabitIconRules.forName("Call grandma") == HabitIconRules.fallback)
        #expect(HabitIconRules.forName("") == HabitIconRules.fallback)
    }

    @Test func everyKeyHasAnIcon() {
        let keys: Set<String> = ["run", "book", "sleep", "music", "study", "tidy", "water", "gym", "calm", "art", "write", "star"]
        for (k, _) in HabitIconRules.rules { #expect(keys.contains(k), "\(k)") }
    }
}
