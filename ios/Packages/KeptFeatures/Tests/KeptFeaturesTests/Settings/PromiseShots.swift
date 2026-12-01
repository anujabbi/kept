import KeptCore
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

enum PromiseFixtures {
    /// The issue's example: "I will exercise for 30 minutes, 4 days a week."
    static let exercise = PromiseRules.fresh(taken: [String](), days: 4)

    /// "I will read 10 pages, every day."
    static let read = PromiseDraft(activity: "Read").pick(PromiseRules.presets[1])

    /// A saved goal of its own, "Swim", 2 days a week: a blank like the presets until "Something else…".
    static let swim = PromiseDraft(activity: "Swim", target: 30, unit: "min", days: 2, custom: true)

    /// "Add your own": "Something else…" with nothing typed yet, so the activity is the text field.
    static let typing = PromiseDraft(activity: "", target: 30, unit: "min", days: 2).somethingElse()

    /// A saved photo habit.
    static let tidy = PromiseRules.ofHabit(title: "Tidy room", proof: .photo, target: 1, unit: "photo")

    /// Three weekly goals already: "Meditate, 20 minutes, every day" with the weekly choices off.
    static let meditate = PromiseDraft(activity: "Meditate", target: 20, unit: "min", custom: true)
    static let atLimit = PromiseLimits.new(daily: 2, weekly: 3)
}

/// One promise state with a golden: the promise it opens on, what the days list allows, the edit
/// page's way out, the list open (if any), and whether Done has been tapped (Sprig cheers).
struct PromiseScreen {
    var name: String
    var initial: PromiseDraft
    var limits = PromiseLimits()
    var remove: PromiseRemove?
    var open: PromiseBlank?
    var done = false
    var form = SprigForm.sprig

    /// The page in this state.
    @MainActor func page() -> PromisePage {
        let model = PromisePageModel(initial: initial, limits: limits)
        if let open { model.onOpen(open) }
        if done { model.done(taken: []) { _, saved in saved() } }
        return PromisePage(model: model, limits: limits, onDone: { _, _ in }, onClose: {}, form: form, remove: remove)
    }
}

/// Every promise state with a golden, by name.
@MainActor let promiseScreens: [PromiseScreen] = [
    PromiseScreen(name: "exercise", initial: PromiseFixtures.exercise),
    PromiseScreen(name: "read_daily", initial: PromiseFixtures.read),
    PromiseScreen(name: "activity_list", initial: PromiseFixtures.exercise, open: .activity),
    PromiseScreen(name: "days_list", initial: PromiseFixtures.exercise, open: .days),
    PromiseScreen(name: "unit_list", initial: PromiseFixtures.exercise, open: .unit),
    PromiseScreen(name: "limit", initial: PromiseFixtures.meditate, limits: PromiseFixtures.atLimit, open: .days),
    PromiseScreen(name: "custom", initial: PromiseFixtures.swim),
    PromiseScreen(name: "typing", initial: PromiseFixtures.typing),
    PromiseScreen(
        name: "photo", initial: PromiseFixtures.tidy, limits: PromiseLimits.savedHabit(daily: 2, weekly: 0),
        remove: PromiseRemove(label: HabitsCopy.remove, allowed: true) {}
    ),
    PromiseScreen(
        name: "edit_last", initial: PromiseFixtures.read, limits: PromiseLimits.savedHabit(daily: 1, weekly: 0),
        remove: PromiseRemove(label: HabitsCopy.remove, allowed: false, note: HabitsCopy.keepOne) {}
    ),
    PromiseScreen(name: "cheer", initial: PromiseFixtures.exercise, done: true, form: .bloom),
]

/// Renders and fit checks of the promise (#218) for one screen size; `prefix` names it.
@MainActor
struct PromiseShots {
    let prefix: String
    let width: Double
    let height: Double

    static let wide = PromiseShots(prefix: "", width: 412, height: 915)
    static let narrow = PromiseShots(prefix: "_360", width: 360, height: 640)

    func shot(_ name: String, _ fontScale: Double) throws {
        guard let screen = promiseScreens.first(where: { $0.name == name }) else { fatalError(name) }
        try SettingsCompare.page("promise\(prefix)_\(name)_font\(fontScale)", fontScale: fontScale, width: width, height: height) { screen.page() }
    }

    /// At font 1.0, 1.3 and 2.0 in every state: no word or blank of the sentence is wider than the
    /// room the sentence has, so each lies inside the screen's width, and every list's rows are whole.
    ///
    /// The Android check also measures the drawn page (the pieces above Done and not overlapping,
    /// Cancel and Done on screen, an open list inside the screen). Those need the laid-out nodes
    /// of a running screen; the renders show them.
    func everyStateFits() {
        let room = width - 48
        for fontScale in [1.0, 1.3, 2.0] {
            for screen in promiseScreens where !screen.done {
                let at = "\(screen.name)\(prefix) at font \(fontScale)"
                let draft = screen.limits.fit(screen.initial)
                for part in draft.parts {
                    switch part {
                    case .words(let text):
                        for word in text.split(separator: " ") {
                            #expect(PromiseShots.sentenceStyle.width(text: String(word), fontScale: fontScale) <= room, "\(at): \(word) runs off the screen")
                        }
                    case .blank(_, let value, _):
                        // A blank wraps between its words; no one word may be wider than the row, less the chevron.
                        for word in value.split(separator: " ") {
                            #expect(PromiseShots.sentenceStyle.width(text: String(word), fontScale: fontScale) <= room, "\(at): \(word) runs off the screen")
                        }
                    }
                }
                if let open = screen.open {
                    let model = PromisePageModel(initial: screen.initial, limits: screen.limits)
                    #expect(!model.options(open, limits: screen.limits).isEmpty, "\(at): the list is empty")
                }
            }
        }
    }

    /// The sentence's type: 40/50, as `PromiseScreen.swift` sets it.
    static let sentenceStyle = DaybreakType.headline.copy(fontSize: 40, lineHeight: 50, letterSpacing: .em(-0.02))
}
