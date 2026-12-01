// Port of feature/recap/RecapFixtures.kt (the fixtures; the fit checks are in RecapFits.swift).

import KeptCore
import KeptData
@testable import KeptFeatures

/// The six outcomes shaped like `A5-Recap`'s script: 2 habits; a 12 day streak (Bloom, 5 of the 7
/// days to Thicket) where it is kept, 0 (Sprig, toward Bud) where it reset. Plus the final form.
enum RecapFixtures {
    private static let date = LocalDate.of(2026, 11, 20)

    private static func ui(
        done: Int, breaks: Int = 0, streak: Int,
        counted: Bool = false, shield: Bool = false, unprotected: Bool = false, writtenOff: Bool = false,
        reset: Bool = false,
        weeklyDue: Int = 0, weeklyMissed: String = ""
    ) -> RecapUi {
        RecapUi(
            record: DayRecordEntity(
                date: date.description, habitsDone: done, habitsTotal: 2, breaksUsed: breaks,
                unprotected: unprotected, broken: breaks > 0, writtenOff: writtenOff, countedForStreak: counted,
                shieldConsumed: shield, formId: SprigForm.forStreak(streak).id, streakEnd: streak, finalized: true,
                weeklyDue: weeklyDue, weeklyDone: 0, weeklyMissed: weeklyMissed
            ),
            date: date,
            streakReset: reset
        )
    }

    static let kept = ui(done: 2, streak: 12, counted: true)
    static let shield = ui(done: 1, streak: 12, shield: true)
    static let lockOff = ui(done: 2, streak: 12, unprotected: true)
    static let slipped = ui(done: 1, breaks: 1, streak: 0, reset: true)
    static let tooLate = ui(done: 2, streak: 0, reset: true)
    static let writtenOff = ui(done: 1, breaks: 4, streak: 0, writtenOff: true, reset: true)
    static let final = ui(done: 2, streak: 120, counted: true)

    /// Both habits done; the day was missed only by a weekly goal's must-do session (story #176).
    static let weekly = ui(done: 2, streak: 0, reset: true, weeklyDue: 1, weeklyMissed: "Exercise")

    /// The same day saved by the shield.
    static let weeklyShield = ui(done: 2, streak: 12, shield: true, weeklyDue: 1, weeklyMissed: "Exercise")

    /// Two goals due and missed, with names as long as a goal's can be (28 characters): the line
    /// runs to five lines, so on a short screen this one page scrolls at font 1.0.
    static let weeklyLong = ui(done: 2, streak: 12, shield: true, weeklyDue: 2, weeklyMissed: "Practice guitar with friends\nRead one chapter of my novel")

    /// Where the fill ends for `ui`: 5 of 7 at day 12, never less than the 16pt minimum.
    static func fraction(_ ui: RecapUi) -> Double { ui.record?.streakEnd == 12 ? 5.0 / 7 : 0 }

    static let all: [(String, RecapUi)] = [
        ("kept", kept), ("shield", shield), ("lockoff", lockOff),
        ("slipped", slipped), ("late", tooLate), ("writtenoff", writtenOff), ("final", final),
        ("weekly", weekly), ("weekly_shield", weeklyShield),
    ]

    /// Everything that must fit at every font scale: `all`, and the longest weekly line.
    static let fits: [(String, RecapUi)] = all + [("weekly_long", weeklyLong)]
}
