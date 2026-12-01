import SwiftUI
import Testing
@testable import KeptUI

/// The Daybreak parts sheet (`A18-Parts`, tab bar, switch, chip) at 412 × 915 and font scale 1.0
/// and 2.0: the sheets of the Android `PartsSheet.kt`, rendered to `ui_parts_*.png` to hold beside
/// the goldens `parts_*.png`.
@MainActor
struct PartsRenderTests {
    private func bannersSheet() -> some View {
        Sheet {
            Note("Lock is off (a required permission is missing). Tapping opens Permissions.")
            LockOffBanner(message: "Usage access is off. Today won't count until it's back on.", onFix: {})
            Note("First landing, once, right after onboarding.")
            FirstLandingBanner(onGotIt: {})
            Note("Past the give-up time with habits left.")
            TooLateBanner()
        }
    }

    private func habitRowsSheet() -> some View {
        Sheet {
            Note("Habit row states: to do, done, done late, photo.")
            DaybreakHabitRow(title: "Exercise", detail: "30 min", state: .toDo, onTick: {}, onUndo: {})
            DaybreakHabitRow(title: "Read", detail: "10 pages", state: .done, onTick: {}, onUndo: {})
            DaybreakHabitRow(title: "Practice", detail: "20 min", state: .doneLate, onTick: {}, onUndo: {})
            DaybreakHabitRow(title: "Tidy room", detail: "", state: .toDo, onTick: {}, onUndo: {}, photo: true)
            Note("No habits yet. Tapping opens Add a habit.")
            AddFirstHabitRow(onClick: {})
        }
    }

    private func buttonsSheet() -> some View {
        Sheet {
            Note("Buttons: primary, secondary, quiet, disabled.")
            PrimaryButton(text: "Primary action", onClick: {})
            SecondaryButton(text: "Secondary action", onClick: {})
            QuietButton(text: "Quiet action", onClick: {}).frame(maxWidth: .infinity)
            PrimaryButton(text: "Disabled", onClick: {}, enabled: false)
        }
    }

    private func controlsSheet() -> some View {
        ZStack(alignment: .bottom) {
            Sheet {
                Note("Switch: on, off.")
                HStack(spacing: 16) {
                    KeptSwitch(checked: true, onCheckedChange: { _ in }, label: "Reminders")
                    KeptSwitch(checked: false, onCheckedChange: { _ in }, label: "Send anonymous usage data")
                }
                Note("Chips: selected, not selected.")
                HStack(spacing: 6) {
                    KeptChip(label: "min", selected: true, onClick: {})
                    KeptChip(label: "pages", selected: false, onClick: {})
                    KeptChip(label: "times", selected: false, onClick: {})
                    KeptChip(label: "glasses", selected: false, onClick: {})
                }
            }
            KeptTabBar(selected: .today, onSelect: { _ in })
        }
    }

    @Test(arguments: [1.0, 2.0])
    func banners(fontScale: Double) throws { try Shot.page("ui_parts_banners_font\(fontScale)", fontScale: fontScale) { bannersSheet() } }

    @Test(arguments: [1.0, 2.0])
    func habitRows(fontScale: Double) throws { try Shot.page("ui_parts_habit_rows_font\(fontScale)", fontScale: fontScale) { habitRowsSheet() } }

    @Test(arguments: [1.0, 2.0])
    func buttons(fontScale: Double) throws { try Shot.page("ui_parts_buttons_font\(fontScale)", fontScale: fontScale) { buttonsSheet() } }

    @Test(arguments: [1.0, 2.0])
    func controls(fontScale: Double) throws { try Shot.page("ui_parts_switch_chip_tabbar_font\(fontScale)", fontScale: fontScale) { controlsSheet() } }

    /// Night and roomy rows, which the Android parts sheet leaves to the Home and lock goldens.
    @Test func habitRowVariants() throws {
        try Shot.page("ui_parts_habit_rows_roomy") {
            Sheet {
                DaybreakHabitRow(title: "Exercise", detail: "30 min", state: .toDo, onTick: {}, onUndo: {}, roomy: true)
                DaybreakHabitRow(title: "Read", detail: "10 pages", state: .done, onTick: {}, onUndo: {}, roomy: true)
                DaybreakHabitRow(title: "Practice", detail: "20 min", state: .doneLate, onTick: {}, onUndo: {}, roomy: true)
                DaybreakHabitRow(title: "Tidy room", detail: "", state: .toDo, onTick: {}, onUndo: {}, photo: true, roomy: true)
            }
        }
        try Shot.page("ui_parts_habit_rows_night") {
            Sheet {
                DaybreakHabitRow(title: "Exercise", detail: "30 min", state: .toDo, onTick: {}, onUndo: {}, night: true)
                DaybreakHabitRow(title: "Read", detail: "10 pages", state: .done, onTick: {}, onUndo: {}, night: true)
                DaybreakHabitRow(title: "Practice", detail: "20 min", state: .doneLate, onTick: {}, onUndo: {}, night: true)
                DaybreakHabitRow(title: "Tidy room", detail: "", state: .toDo, onTick: {}, onUndo: {}, photo: true, night: true)
            }
            .background(Sky.lockGround)
        }
    }
}
