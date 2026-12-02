import KeptCore
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

enum PromisesFixtures {
    private static func habit(_ id: Int, _ title: String, _ amount: String, _ order: Int) -> PromiseItem {
        PromiseItem(id: id, days: nil, title: title, iconKey: HabitIconRules.forName(title), amount: amount, order: order)
    }

    private static func goal(_ id: Int, _ title: String, _ amount: String, _ days: Int, _ order: Int) -> PromiseItem {
        PromiseItem(id: id, days: days, title: title, iconKey: HabitIconRules.forName(title), amount: amount, order: order)
    }

    /// The mockup's six (#236): 4 every day, 2 weekly, in the person's order.
    static let six: [PromiseItem] = [
        habit(1, "Read", PromiseListCopy.habitAmount(photo: false, target: 10, unit: "pages"), 0),
        goal(1, "Exercise", PromiseListCopy.goalAmount(title: "Exercise", target: 30, unit: "min"), 4, 1),
        habit(2, "Drink water", PromiseListCopy.habitAmount(photo: false, target: 8, unit: "glasses"), 2),
        habit(3, "Tidy room", PromiseListCopy.habitAmount(photo: true, target: 1, unit: "photo"), 3),
        goal(2, "Study", PromiseListCopy.goalAmount(title: "Study", target: 45, unit: "min"), 2, 4),
        habit(4, "Practice guitar", PromiseListCopy.habitAmount(photo: false, target: 20, unit: "min"), 5),
    ]

    /// Both sides full: ten habits and three weekly goals, so Add gives way to the limit line.
    static let full: [PromiseItem] = six + [
        habit(5, "Journal", PromiseListCopy.habitAmount(photo: false, target: 2, unit: "pages"), 6),
        habit(6, "Meditate", PromiseListCopy.habitAmount(photo: false, target: 10, unit: "min"), 7),
        habit(7, "Call grandma", PromiseListCopy.habitAmount(photo: false, target: 1, unit: "times"), 8),
        habit(8, "Push-ups", PromiseListCopy.habitAmount(photo: false, target: 3, unit: "times"), 9),
        habit(9, "Stretch", PromiseListCopy.habitAmount(photo: false, target: 10, unit: "min"), 10),
        habit(10, "Walk the dog", PromiseListCopy.habitAmount(photo: false, target: 1, unit: "times"), 11),
        goal(3, "Swim", PromiseListCopy.goalAmount(title: "Swim", target: 30, unit: "min"), 1, 12),
    ]
}

/// Every state, by golden name.
@MainActor let promisesScreens: [(String, [PromiseItem])] = [
    ("list", PromisesFixtures.six),
    ("full", PromisesFixtures.full),
]

/// Renders and fit checks of Your promises (#236) for one screen size; `prefix` names it.
@MainActor
struct PromisesShots {
    let prefix: String
    let width: Double
    let height: Double

    static let wide = PromisesShots(prefix: "", width: 412, height: 915)
    static let narrow = PromisesShots(prefix: "_360", width: 360, height: 640)

    private func content(_ name: String) -> PromisesContent {
        guard let screen = promisesScreens.first(where: { $0.0 == name }) else { fatalError(name) }
        return PromisesContent(items: screen.1, onBack: {}, onAdd: {}, onOpen: { _ in })
    }

    func shot(_ name: String, _ fontScale: Double) throws {
        try SettingsCompare.page("promises\(prefix)_\(name)_font\(fontScale)", fontScale: fontScale, width: width, height: height) { content(name) }
    }

    /// The list scrolled to its end: the last card, Add a habit and the count.
    func shotEnd(_ name: String, _ fontScale: Double) throws {
        try SettingsCompare.page(
            "promises\(prefix)_\(name)_end_font\(fontScale)", fontScale: fontScale, width: width, height: height,
            // No golden shows the full list before it scrolls; the six share its header and title.
            scrolledFrom: "promises\(prefix)_list_font\(fontScale)", toEnd: true, tail: 16
        ) { content(name) }
    }

    /// At font 1.0, 1.3 and 2.0 in every state: the title does not split inside a word, and no
    /// word of a card's name or amount is wider than the room a card gives its text.
    ///
    /// The Android check also measures the drawn page (every card, chip, the Add row and the count
    /// on screen once scrolled to). Those need the laid-out nodes of a running screen; the renders
    /// show them.
    func everyStateFits() {
        for fontScale in [1.0, 1.3, 2.0] {
            for (name, items) in promisesScreens {
                let at = "\(name)\(prefix) at font \(fontScale)"
                let title = fitLongestWord(text: PromiseListCopy.title, style: DaybreakType.pageTitle, width: width - 48, fontScale: fontScale)
                for word in PromiseListCopy.title.split(separator: " ") {
                    #expect(title.width(text: String(word), fontScale: fontScale) <= width - 48, "\(at): the title splits inside a word")
                }
                // A card: 20pt sides of the list, 14pt sides of the card, the 40pt tile, two 14pt gaps and the 18pt chevron.
                let room = width - 40 - 28 - 40 - 28 - 18
                for p in items {
                    for word in p.title.split(separator: " ") {
                        #expect(DaybreakType.rowTitle.width(text: String(word), fontScale: fontScale) <= room, "\(at): \(word) splits inside a word")
                    }
                    #expect(DaybreakType.caption.width(text: p.amount, fontScale: fontScale) <= room, "\(at): \(p.amount) does not fit its line")
                }
            }
        }
    }
}
