// Port of feature/settings/HistoryScreen.kt.

import KeptCore
import KeptData
import KeptUI
import SwiftUI

private typealias D = DaybreakColors

/// Settings → History (`A15-History`). Tapping a day opens its recap, as the old list did.
public struct HistoryScreen: View {
    private let onBack: () -> Void
    private let onOpenRecap: (String) -> Void
    @State private var vm: SettingsViewModel

    public init(deps: Dependencies, onBack: @escaping () -> Void, onOpenRecap: @escaping (String) -> Void) {
        self.onBack = onBack
        self.onOpenRecap = onOpenRecap
        _vm = State(initialValue: SettingsViewModel(deps: deps))
    }

    public var body: some View {
        HistoryContent(records: vm.state.history, bestStreak: vm.state.sprig.bestStreak, onBack: onBack, onOpenDay: onOpenRecap)
            .task { await vm.run() }
    }
}

/// How one outcome's dot and label are drawn (`A15` script, `kinds`): the dot's fill, its 2pt
/// ring and whether that ring is dashed, then the label's colour.
struct HistoryLook: Equatable {
    var fill: Color
    var ring: Color
    var dashed: Bool
    var ink: Color
}

func historyLook(_ o: RecapOutcome) -> HistoryLook {
    switch o {
    case .kept: HistoryLook(fill: D.streakGold, ring: D.streakGold, dashed: false, ink: D.amberLabel)
    case .shield: HistoryLook(fill: D.shieldTint, ring: D.shieldBlue, dashed: false, ink: D.shieldInk)
    case .slipped: HistoryLook(fill: D.missedDay, ring: D.disabled, dashed: false, ink: D.muted)
    case .tooLate: HistoryLook(fill: D.lateTint, ring: D.lateRing, dashed: false, ink: D.amberLabel)
    case .lockOff: HistoryLook(fill: .clear, ring: D.faint, dashed: true, ink: D.muted)
    case .writtenOff: HistoryLook(fill: D.dangerTint, ring: D.danger, dashed: false, ink: D.danger)
    }
}

/// The two rules of the Android `feature/recap/RecapRules.kt` that a history row needs. That file
/// belongs to the recap feature; these are kept private here so the two cannot clash, and should
/// give way to `RecapRules` once both are in.
private enum HistoryRules {
    /// The recap outcome for a day record (`RecapOutcome.of`).
    static func outcome(_ r: DayRecordEntity) -> RecapOutcome {
        RecapOutcome.of(
            counted: r.countedForStreak, unprotected: r.unprotected, writtenOff: r.writtenOff, shieldConsumed: r.shieldConsumed,
            habitsDone: r.habitsDone, habitsTotal: r.habitsTotal, weeklyMissed: r.weeklyDone < r.weeklyDue
        )
    }

    /// The weekly goals to name for `r`'s day (story #176): the ones whose must-do session was not
    /// logged in time, when that is why the day slipped or needed the shield. A day the lock was
    /// off, or one written off, has its own reason and names none.
    static func weeklyMissed(_ r: DayRecordEntity) -> [String] {
        switch outcome(r) {
        case .slipped, .shield: WeeklyMissedCopy.read(r.weeklyMissed)
        default: []
        }
    }
}

/// What one history row shows: the day, "{done} of {total}", the outcome's label and look, and
/// the line naming a missed weekly goal, if that is why the day went as it did.
struct HistoryDay: Equatable {
    /// The record's ISO date: the row's identity, and what a tap opens.
    var date: String
    var day: String
    var count: String
    var label: String
    var look: HistoryLook
    var weeklyLine: String?

    static func of(_ r: DayRecordEntity) -> HistoryDay {
        let outcome = HistoryRules.outcome(r)
        let weeklyMissed = HistoryRules.weeklyMissed(r)
        return HistoryDay(
            date: r.date,
            day: LocalDate.parse(r.date).map(SettingsCopy.date) ?? r.date,
            count: SettingsCopy.habitsDone(done: r.habitsDone, total: r.habitsTotal),
            label: SettingsCopy.outcome(outcome),
            look: historyLook(outcome),
            weeklyLine: weeklyMissed.isEmpty ? nil : WeeklyMissedCopy.historyLine(weeklyMissed)
        )
    }

    /// What VoiceOver reads for the row, one button: date, count, outcome, and the reason if any.
    var read: [String] { [day, count, label] + (weeklyLine.map { [$0] } ?? []) }
}

/// The history page without the view model: back arrow, "History", "Your last 14 days. Best
/// streak: {n} days.", then the last 14 recorded days, newest first, in one card; or, before the
/// first recap, a card saying when it lands. `records` is newest first.
struct HistoryContent: View {
    let records: [DayRecordEntity]
    let bestStreak: Int
    let onBack: () -> Void
    let onOpenDay: (String) -> Void

    /// The rows the page shows: the newest `SettingsCopy.historyDays` of `records`.
    static func days(_ records: [DayRecordEntity]) -> [HistoryDay] {
        records.prefix(SettingsCopy.historyDays).map(HistoryDay.of)
    }

    var body: some View {
        let days = Self.days(records)
        StepPage(header: .back(onBack: onBack), title: SettingsCopy.history, line: SettingsCopy.historyLine(bestStreak), bodySpacing: 0) {
            if days.isEmpty {
                let shape = RoundedRectangle(cornerRadius: 22, style: .circular)
                KeptText(SettingsCopy.historyEmpty, style: DaybreakType.body, color: D.muted)
                    .accessibilityIdentifier("history_empty")
                    .padding(.horizontal, 16).padding(.vertical, 18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(D.white, in: shape)
                    .overlay { shape.strokeBorder(D.lineSoft, lineWidth: 1.5) }
                    .clipShape(shape)
            } else {
                ForEach(Array(days.enumerated()), id: \.element.date) { i, day in
                    HistoryRow(day: day, first: i == 0, last: i == days.count - 1) { onOpenDay(day.date) }
                }
            }
        }
        .accessibilityIdentifier("settings_history_page")
    }
}

/// One day (`A15`): at least 54pt, 16pt sides; a 14pt dot, the date 15/700, "{done} of {total}"
/// 13/600 muted, and the outcome label 13/700 right-aligned in at least 92pt. When the date and
/// the two values do not fit on one line (a narrow screen at a large font) the values go under
/// the date, so nothing is split or cut off. VoiceOver reads the row as one button: date, count
/// and outcome.
///
/// A day that slipped or took the shield because a weekly goal's must-do session was missed says
/// so under the date and the values, naming the goal (story #176): "2 of 2 · Missed" alone would
/// not explain itself.
private struct HistoryRow: View {
    let day: HistoryDay
    let first: Bool
    let last: Bool
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            HStack(alignment: .center, spacing: 12) {
                Dot(look: day.look)
                VStack(alignment: .leading, spacing: 2) {
                    SettingsFlowRow(arrangement: .spaceBetween, lineSpacing: 2) {
                        KeptText(day.day, style: DaybreakType.body.copy(fontWeight: .bold), color: D.ink, softWrap: false, maxLines: 1)
                            .fixedSize()
                            .accessibilityIdentifier("history_date_\(day.date)")
                            .padding(.trailing, 12)
                            .flowAlignment(.center)
                        HStack(alignment: .center, spacing: 12) {
                            KeptText(day.count, style: DaybreakType.caption, color: D.muted, fontWeight: .semiBold, softWrap: false, maxLines: 1)
                                .fixedSize()
                            KeptText(day.label, style: DaybreakType.caption, color: day.look.ink, fontWeight: .bold, textAlign: .end, softWrap: false, maxLines: 1)
                                .fixedSize()
                                .frame(minWidth: 92, alignment: .trailing)
                                .accessibilityIdentifier("history_label_\(day.date)")
                        }
                        .flowAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let weeklyLine = day.weeklyLine {
                        KeptText(weeklyLine, style: DaybreakType.caption, color: D.muted, fontWeight: .semiBold)
                            .accessibilityIdentifier("history_weekly_\(day.date)")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .cardSegment(first: first, last: last)
        }
        .buttonStyle(PressTint(shape: Rectangle()))
        .accessibilityElement()
        .accessibilityLabel(day.read.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("history_\(day.date)")
    }
}

/// 14pt, its fill and a 2pt ring, dashed for a day the lock was off.
private struct Dot: View {
    let look: HistoryLook

    var body: some View {
        Circle().fill(look.fill)
            .overlay { Circle().strokeBorder(look.ring, style: StrokeStyle(lineWidth: 2, dash: look.dashed ? [3, 2] : [])) }
            .frame(width: 14, height: 14)
    }
}
