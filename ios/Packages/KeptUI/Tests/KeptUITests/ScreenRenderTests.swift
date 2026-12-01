import KeptCore
import SwiftUI
import Testing
@testable import KeptUI

/// Whole Android screens rebuilt from the shared components alone (no Sprig, which another
/// package draws), each rendered to `ui_<golden name>.png` to hold beside its golden. They show
/// the components in the layouts the screens really use: the page frame, the title's tight
/// lines, the grouped rows, the cards, the slider and the sky.
@MainActor
struct ScreenRenderTests {
    private typealias D = DaybreakColors

    // MARK: onboarding_habits

    private func presetRow(_ t: HabitTemplate, detail: String, picked: Bool, cadence: String?) -> some View {
        PromiseCard(
            icon: DaybreakIcons.habit(t.iconKey) ?? HabitIcons.of(t.iconKey),
            title: t.title,
            detail: detail,
            action: .toggleable(value: picked, onValueChange: { _ in }),
            tag: "onboarding_habit_\(t.title)",
            picked: picked,
            chip: { if picked, let cadence { CadenceChip(label: cadence, tag: "onboarding_cadence_\(t.title)", onClick: {}, description: "\(t.title), \(cadence). Change how often") } },
            trailing: {
                Circle().fill(picked ? D.purple : .clear).frame(width: 28, height: 28)
                    .overlay { Circle().strokeBorder(picked ? D.purple : D.ring, lineWidth: 2) }
                    .overlay { if picked { Icon(DaybreakIcons.Check, tint: D.white).frame(width: 15, height: 15) } }
            }
        )
    }

    private func habitsStep() -> some View {
        let t = HabitTemplates.list
        return StepPage(
            header: .progress(step: 2, total: 7, onBack: {}),
            title: "What habits will you keep?",
            line: "Pick two or three. You can change them later.",
            footer: {
                PrimaryButton(text: "Continue", onClick: {})
                KeptText("1 daily habit · 1 weekly goal", style: DaybreakType.caption, color: D.muted, fontWeight: .semiBold, textAlign: .center)
            },
            body: {
                presetRow(t[0], detail: "30 min", picked: true, cadence: "4 days a week")
                presetRow(t[1], detail: "10 pages", picked: true, cadence: "Every day")
                presetRow(t[2], detail: "20 min", picked: false, cadence: nil)
                presetRow(t[3], detail: "45 min", picked: false, cadence: nil)
                presetRow(t[4], detail: "Photo check-in", picked: false, cadence: nil)
                DashedAddRow(label: "Add your own", tag: "onboarding_add_own", onClick: {})
            }
        )
    }

    @Test(arguments: [1.0, 2.0])
    func onboardingHabits(fontScale: Double) throws {
        try Shot.page("ui_onboarding_habits_font\(fontScale)", fontScale: fontScale) { habitsStep() }
    }

    // MARK: settings_settings

    private func settings(night: Bool = false) -> some View {
        // `SettingsSky`: the title 64 below the top, the crest at 142, the sky 52 further.
        let skyHeight = 142 + Hill.rise
        let titleWidth = 412.0 - 24 - 14 - 130 - 8
        return ZStack(alignment: .bottom) {
            KeptScroll {
                VStack(alignment: .leading, spacing: 0) {
                    SkyScaffold(sky: Sky.lilac, skyHeight: skyHeight, skyContent: {
                        KeptText("Settings", style: fitLongestWord(text: "Settings", style: DaybreakType.headline, width: titleWidth), color: D.ink)
                            .frame(width: titleWidth, alignment: .leading)
                            .padding(.top, 64).padding(.leading, 24)
                    })
                    .frame(height: skyHeight)
                    VStack(alignment: .leading, spacing: 22) {
                        RowGroup(title: "Your promise") {
                            ValueRow(title: "Your promises", value: RowValue(text: "6"), onClick: {}, hint: "4 every day, 2 weekly", first: true, tag: "settings_promises")
                            ValueRow(title: "Lock apps from", value: RowValue(text: "7:00 am"), onClick: {}, tag: "settings_lock_from")
                            ValueRow(title: "Give-up time", value: RowValue(text: "9:00 pm"), onClick: {}, hint: "After this, apps open and the day is missed", tag: "settings_give_up")
                        }
                        RowGroup(title: "Lock") {
                            ValueRow(title: "Exceptions", value: RowValue(text: "2 apps"), onClick: {}, hint: "Apps that never lock", first: true)
                            ValueRow(title: "Unlock length after a break", value: RowValue(text: "30 min"), onClick: {})
                            ValueRow(title: "Permissions", value: RowValue(text: "All set", color: D.green, dot: D.greenBright), onClick: {})
                        }
                        RowGroup(title: "Night lockdown") {
                            SwitchRow(title: "Night lockdown", hint: "Apps lock at night so you stop scrolling", checked: night, onCheckedChange: { _ in }, first: true)
                            if night {
                                ValueRow(title: "Starts", value: RowValue(text: "11:00 pm"), onClick: {})
                                ValueRow(title: "Ends", value: RowValue(text: "7:00 am"), onClick: {})
                            }
                        }
                        RowGroup(title: "Reminders and privacy") {
                            SwitchRow(title: "Reminders", hint: "Three nudges a day", checked: true, onCheckedChange: { _ in }, first: true)
                            SwitchRow(title: "Send anonymous usage data", hint: "No name, no email, never which apps you use.", checked: false, onCheckedChange: { _ in })
                        }
                    }
                    .padding(EdgeInsets(top: 2, leading: 20, bottom: 28, trailing: 20))
                }
            }
            .padding(.bottom, 75.5)
            KeptTabBar(selected: .settings, onSelect: { _ in })
        }
    }

    @Test(arguments: [1.0, 2.0])
    func settingsPage(fontScale: Double) throws {
        try Shot.page("ui_settings_settings_font\(fontScale)", fontScale: fontScale) { settings() }
    }

    // MARK: onboarding_shutdown (the card with the two sliders)

    private func sliderTime(_ label: String, _ time: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            KeptText(label, style: DaybreakType.bodySmall.copy(fontWeight: .semiBold), color: D.muted)
            KeptText(time, style: BigTimeStyle, color: D.ink)
        }
    }

    @Test func timeSliders() throws {
        let fromLabels: [(Double, String)] = [(0, "8 pm"), (1.0 / 3, "10 pm"), (2.0 / 3, "midnight"), (1, "2 am")]
        let untilLabels: [(Double, String)] = [(0, "5 am"), (0.5, "7:30 am"), (1, "10 am")]
        let sentence: [(String, Bool)] = [("From ", false), ("11:00 pm", true), (" to ", false), ("7:00 am", true), (", apps stay locked. Phone, messages and maps still work.", false)]
        let style = DaybreakType.bodySmall.copy(lineHeight: 14 * 1.45)
        try Shot.page("ui_time_sliders", height: nil) {
            VStack(alignment: .leading, spacing: 0) {
                sliderTime("Shutdown at", "11:00 pm")
                TimeSlider(index: 12, steps: 24, label: "Shutdown at", valueText: "11:00 pm", labels: fromLabels, onChange: { _ in }, tag: "shutdown_from_slider")
                Rectangle().fill(D.line).frame(height: 1.5).padding(.vertical, 12)
                sliderTime("Phone back at", "7:00 am")
                TimeSlider(index: 8, steps: 20, label: "Phone back at", valueText: "7:00 am", labels: untilLabels, onChange: { _ in }, tag: "shutdown_until_slider")
                KeptText(boldParts(sentence), style: style, color: D.inkSoft).padding(.top, 10)
            }
            .padding(16)
            .background(D.white, in: RoundedRectangle(cornerRadius: 22, style: .circular))
            .padding(20)
        }
    }

    // MARK: the sky, with every head style on it

    @Test func skyAndHeadlines() throws {
        try Shot.page("ui_sky_headlines") {
            SkyScaffold(sky: Sky.night, skyHeight: 420, skyContent: {
                VStack(alignment: .leading, spacing: 12) {
                    KeptText("Habits first.\nThen your phone.", style: DaybreakType.display, color: D.skyTextLight)
                    KeptText("Two to go, then your apps open.", style: DaybreakType.headline, color: D.skyTextLight)
                    KeptText("12:34", style: DaybreakType.timer, color: D.skyTextLight)
                }
                .padding(.top, 40).padding(.horizontal, 24)
            }, content: {
                VStack(alignment: .leading, spacing: 10) {
                    KeptText("What habits will you keep?", style: DaybreakType.pageTitle, color: D.ink)
                    KeptText("Section title", style: DaybreakType.section, color: D.ink)
                    KeptText("Body text runs at fifteen over twenty-one, in the medium cut, and wraps onto a second line here.", style: DaybreakType.body, color: D.muted)
                    GoogleSignInButton(busy: false, onClick: {})
                    GoogleSignInButton(busy: true, onClick: {})
                    HStack(spacing: 8) {
                        PrimaryButton(text: "Add a habit", onClick: {}, icon: DaybreakIcons.Plus)
                        SecondaryButton(text: "Share", onClick: {}, contentPadding: EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                    }
                }
                .padding(24)
            })
        }
    }

    // MARK: the pre-Daybreak components a few screens still use

    @Test func legacyComponents() throws {
        try Shot.page("ui_components_legacy", height: nil) {
            VStack(alignment: .leading, spacing: 12) {
                ScreenTitle(title: "Screen title", subtitle: "A line under it")
                SectionLabel(text: "Section label", trailing: "trailing")
                KeptCard {
                    KeyValueRow(key: "Streak", value: "12 days")
                    KeyValueRow(key: "Best", value: "30 days", divider: false)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 8) {
                    Pill(text: "Shield ready", icon: DaybreakIcons.Shield)
                    Pill(text: "3 days", background: LightColors.purple50, foreground: LightColors.purple900, icon: DaybreakIcons.Flame)
                    Avatar(initials: "AB")
                }
                ThinProgress(fraction: 0.4)
                InfoBox(text: "An info box with an icon, whose text wraps onto a second line when it is long enough to.", icon: DaybreakIcons.Clock)
                WeekDots(days: [.done, .shielded, .missed, .unprotected, .done, .today, .future], color: LightColors.purple400)
                Selectable(selected: true, onClick: {}) { KeptText("Selected", style: KeptTypography.titleSmall) }
                Selectable(selected: false, onClick: {}) { KeptText("Not selected", style: KeptTypography.titleSmall) }
                Centered { MutedText(text: "Muted, centred", align: .center) }
                AddRow(title: "Add a weekly goal", line: "Something you do a few days a week.", onClick: {})
                PromiseCard(icon: HabitIcons.daybreak("calm"), title: "Meditate", detail: "Once a day", action: .clickable(onClickLabel: "Change", onClick: {}), tag: "promise_1",
                            chip: { CadenceChip(label: "Every day", tag: "promise_1_chip") },
                            trailing: { Icon(DaybreakIcons.Chevron, tint: D.faint).frame(width: 18, height: 18) })
            }
            .padding(20)
        }
    }
}
