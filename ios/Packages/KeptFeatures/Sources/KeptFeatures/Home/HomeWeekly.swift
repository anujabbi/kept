// Port of feature/home/HomeWeekly.kt.

import KeptCore
import KeptData
import KeptUI
import SwiftUI

// Home's weekly goals (issue #165, Home; story #174), from weekly goals mockup 4: the "This week"
// header, a card per goal, and the "Add a weekly goal" row when there is none. What a card says
// is worked out by `WeeklyCard` in KeptCore; this file only draws it.

private typealias D = DaybreakColors

/// What a goal's card shows this week. `lockEndedToday` is true once today's give-up time has passed.
func weeklyCard(_ g: WeeklyGoalWeek, lockEndedToday: Bool) -> WeeklyCard {
    WeeklyCard.of(
        activity: g.goal.title, week: g.week, lockEndedToday: lockEndedToday,
        goalTarget: WeeklyGoalCopy.target(value: g.goal.targetValue, unit: g.goal.unit), daysPerWeek: g.goal.daysPerWeek
    )
}

/// "This week · Sun to Sat", then a card per goal, or the add row when there are no goals.
/// The header is inset by 4pt like "Today" in the roomy layout. `lockEndedToday` is true once
/// today's give-up time has passed, when a must-do day's card stops promising a lock.
struct WeeklySection: View {
    let goals: [WeeklyGoalWeek]
    let actions: HomeActions
    var lockEndedToday = false

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        VStack(alignment: .leading, spacing: PixelGrid(scale: displayScale).snap(10)) {
            HStack(alignment: .bottom, spacing: 0) {
                KeptText(WeeklyCardCopy.section, style: DaybreakType.section, color: D.ink)
                Spacer(minLength: 0)
                KeptText(WeeklyCardCopy.span, style: DaybreakType.bodySmall, color: D.muted, fontWeight: .semiBold, maxLines: 1)
                    .fixedSize()
                    .layoutPriority(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 4)
            if goals.isEmpty {
                AddRow(title: WeeklyCardCopy.add, line: WeeklyCardCopy.addLine, onClick: actions.onAddWeeklyGoal).testTag("home_weekly_add")
            }
            ForEach(goals, id: \.id) { g in
                WeeklyGoalCard(
                    id: g.id,
                    activity: g.goal.title,
                    card: weeklyCard(g, lockEndedToday: lockEndedToday),
                    onDone: { actions.onWeeklyDone(g.id) },
                    onUndo: { actions.onWeeklyUndo(g.id) }
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .testTag("home_weekly")
    }
}

/// One goal's week: "{activity} · {done} of {target} this week", a segment per session of the
/// target, the Su–Sa strip, the status line, and today's row, which is a habit row: a tap logs
/// today's session, holding it once done undoes it.
struct WeeklyGoalCard: View {
    let id: Int
    let activity: String
    let card: WeeklyCard
    let onDone: () -> Void
    let onUndo: () -> Void

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .circular)
        // Lengths that are not whole pixels at this density go on the pixel grid, as Android puts them.
        let grid = PixelGrid(scale: displayScale)
        VStack(alignment: .leading, spacing: grid.snap(12)) {
            VStack(alignment: .leading, spacing: grid.snap(2)) {
                KeptText(card.title, style: DaybreakType.rowTitle.copy(fontSize: 17, lineHeight: 22), color: D.ink, fontWeight: .extraBold)
                    .testTag("home_weekly_title_\(id)")
                if let firstWeekLine = card.firstWeekLine {
                    KeptText(firstWeekLine, style: DaybreakType.caption, color: D.muted, fontWeight: .semiBold)
                        .testTag("home_weekly_first_week_\(id)")
                }
            }
            if card.segments > 0 {
                HStack(alignment: .top, spacing: 6) {
                    ForEach(0..<card.segments, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 5, style: .circular).fill(i < card.filled ? D.streakGold : D.line)
                            .frame(maxWidth: .infinity).frame(height: grid.snap(10))
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            }
            HStack(alignment: .top, spacing: 6) {
                ForEach(Array(card.days.enumerated()), id: \.offset) { index, day in
                    StripDay(day: day).testTag("home_weekly_strip_\(id)_\(index)")
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .contain)
            .testTag("home_weekly_strip_\(id)")
            StatusLine(status: card.status).testTag("home_weekly_status_\(id)")
            DaybreakHabitRow(
                title: activity,
                detail: card.todayDetail,
                state: card.doneToday ? .done : .toDo,
                onTick: onDone,
                onUndo: onUndo
            )
            .testTag("home_weekly_today_\(id)")
        }
        .padding(EdgeInsets(top: 16, leading: 16, bottom: grid.snap(14), trailing: 16))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(D.white, in: shape)
        .overlay { shape.strokeBorder(D.rowLine, lineWidth: 2).allowsHitTesting(false) }
        .clipShape(shape)
        .accessibilityElement(children: .contain)
        .testTag("home_weekly_card_\(id)")
    }
}

/// The state's name as its tag carries it: Android's enum name in lower case.
private func stateTag(_ state: WeeklyGoalRules.DayState) -> String {
    switch state {
    case .done: "done"
    case .skipped: "skipped"
    case .today: "today"
    case .comingUp: "coming_up"
    case .notCounted: "not_counted"
    }
}

/// One day of the strip: a 28pt circle over "Su" to "Sa"; VoiceOver hears the day and its state.
private struct StripDay: View {
    let day: WeeklyCardDay

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let grid = PixelGrid(scale: displayScale)
        VStack(alignment: .center, spacing: grid.snap(5)) {
            ZStack {
                circle
                mark
            }
            .frame(width: grid.snap(28), height: grid.snap(28))
            .accessibilityIdentifier("home_weekly_day_\(stateTag(day.state))")
            KeptText(
                day.label,
                style: DaybreakType.smallLabel,
                color: day.isToday ? D.purple : D.muted,
                fontWeight: day.isToday ? .extraBold : .semiBold,
                softWrap: false,
                maxLines: 1
            )
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day.spoken)
    }

    @ViewBuilder private var circle: some View {
        switch day.state {
        case .done: Circle().fill(D.streakGold)
        case .skipped: Circle().fill(D.missedDay)
        case .today: Color.clear.dashedBorder(width: 2, color: D.purple, radius: 14, dash: 4, gap: 3)
        case .comingUp: Circle().strokeBorder(D.weekRing, lineWidth: 2)
        // Neither a ring nor a fill: the goal did not count this day.
        case .notCounted: Color.clear
        }
    }

    @ViewBuilder private var mark: some View {
        switch day.state {
        case .done: Icon(DaybreakIcons.Check, tint: D.ink).frame(width: 15, height: 15)
        case .skipped: RoundedRectangle(cornerRadius: 2, style: .circular).fill(D.faint).frame(width: 10, height: 2.5)
        case .notCounted: Circle().fill(D.ring).frame(width: 6, height: 6)
        case .today, .comingUp: EmptyView()
        }
    }
}

private struct StatusLine: View {
    let status: WeeklyCardStatus
    @Environment(\.keptFontScale) private var fontScale

    var body: some View {
        let look: (icon: ImageVector, tint: Color, ink: Color) = switch status {
        case .onTrack: (DaybreakIcons.Check, D.green, D.green)
        case .todayCounts: (DaybreakIcons.Clock, D.amber, D.amberLabel)
        case .doneToday: (DaybreakIcons.Check, D.muted, D.muted)
        case .lockEnded: (DaybreakIcons.Clock, D.muted, D.muted)
        }
        // The icon grows with the text, so it still sits on the first line at a large font.
        let iconSize = FontScaling.points(sp: 14, fontScale: fontScale)
        let iconTop = FontScaling.points(sp: 2, fontScale: fontScale)
        HStack(alignment: .top, spacing: 6) {
            Icon(look.icon, tint: look.tint).frame(width: iconSize, height: iconSize).padding(.top, iconTop)
            KeptText(status.line, style: DaybreakType.caption, color: look.ink, fontWeight: .semiBold)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
