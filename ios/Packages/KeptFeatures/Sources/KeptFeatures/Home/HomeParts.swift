// Port of feature/home/HomeParts.kt.

import KeptCore
import KeptData
import KeptUI
import SwiftUI

// Home-only parts, ported from `Main.dc.html` and `A2-Home-6.dc.html`: the streak pill, the
// week row and the "Shield ready" button with its card.

private typealias D = DaybreakColors

/// The streak pill's words: 14pt bold.
let streakTextStyle = DaybreakType.bodySmall.copy(lineHeight: 18, fontWeight: .bold)

/// "{n} day streak" on the sky (`Main`): 32pt, white at 28%, never wraps.
struct StreakPill: View {
    let days: Int
    let ink: Color

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            Icon(DaybreakIcons.Flame, tint: ink).frame(width: 14, height: 14)
            KeptText(HomeCopy.streak(days), style: streakTextStyle, color: ink, softWrap: false, maxLines: 1, overflow: .ellipsis)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 32)
        .background(D.white.opacity(0.28), in: RoundedRectangle(cornerRadius: 16, style: .circular))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .circular))
        .testTag("home_streak")
    }
}

/// What a day in the week row shows (spec, Home): kept, shielded, today (not yet kept), missed,
/// or a day the lock was off. Today turns gold once it is finished in time.
func dayDot(isToday: Bool, record: DayRecordEntity?, todayKept: Bool) -> DayDot {
    if isToday { return todayKept ? .done : .today }
    guard let record else { return .missed }
    // Hollow, not grey: a day the lock was off is KEPT's failure, and it costs nothing (issue #2).
    if record.unprotected && !record.writtenOff { return .unprotected }
    if record.countedForStreak { return .done }
    // The shield cannot save a written-off day (issue #143), whatever an older build recorded.
    if record.writtenOff { return .missed }
    if record.shieldConsumed { return .shielded }
    return .missed
}

func dayWord(_ d: DayDot) -> String {
    switch d {
    case .done: "kept"
    case .shielded: "saved by the shield"
    case .today: "today"
    case .unprotected: "lock was off, doesn't count"
    case .missed, .future: "missed"
    }
}

/// The dot's name as its tag carries it: Android's enum name in lower case.
private func dayTag(_ d: DayDot) -> String {
    switch d {
    case .done: "done"
    case .shielded: "shielded"
    case .missed: "missed"
    case .unprotected: "unprotected"
    case .future: "future"
    case .today: "today"
    }
}

/// "MONDAY" as "Monday": the weekday in full, as VoiceOver reads it. The copy is English and fixed.
func weekdayName(_ day: DayOfWeek) -> String {
    String(day.name.prefix(1)) + day.name.dropFirst().lowercased()
}

/// The weekday's initial under its circle: "M", "T", "W".
func weekdayInitial(_ day: DayOfWeek) -> String { String(day.name.prefix(1)) }

/// What VoiceOver says for one day of the week row: "Wednesday, kept".
func weekDaySpoken(date: LocalDate, dot: DayDot) -> String { "\(weekdayName(date.dayOfWeek)), \(dayWord(dot))" }

/// One day of the week row: a 30pt circle over its weekday initial.
private struct WeekDay: View {
    let date: LocalDate
    let dot: DayDot

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        // Lengths that are not whole pixels at this density go on the pixel grid, as Android puts them.
        let grid = PixelGrid(scale: displayScale)
        VStack(alignment: .center, spacing: grid.snap(5)) {
            circle.frame(width: grid.snap(30), height: grid.snap(30)).accessibilityIdentifier("home_day_\(dayTag(dot))")
            KeptText(weekdayInitial(date.dayOfWeek), style: DaybreakType.smallLabel, color: D.muted, fontWeight: .semiBold, maxLines: 1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(weekDaySpoken(date: date, dot: dot))
    }

    @ViewBuilder private var circle: some View {
        switch dot {
        case .done: Circle().fill(D.streakGold)
        case .shielded: Circle().fill(D.shieldTint).overlay { Circle().strokeBorder(D.shieldBlue, lineWidth: 2) }
        case .today: Color.clear.dashedBorder(width: 2, color: D.purple, radius: 15, dash: 4, gap: 3)
        case .unprotected: Color.clear.dashedBorder(width: 2, color: D.faint, radius: 15, dash: 4, gap: 3)
        case .missed, .future: Circle().fill(D.missedDay)
        }
    }
}

/// "Last 7 days" with the best streak, then seven days oldest first.
struct WeekSection: View {
    let days: [(LocalDate, DayDot)]
    let best: Int

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 0) {
                KeptText("Last 7 days", style: DaybreakType.section, color: D.ink)
                Spacer(minLength: 0)
                KeptText(HomeCopy.bestStreak(best), style: DaybreakType.bodySmall, color: D.muted, fontWeight: .semiBold, maxLines: 1)
                    .fixedSize()
                    .layoutPriority(1)
            }
            .frame(maxWidth: .infinity)
            Spacer().frame(height: PixelGrid(scale: displayScale).snap(10))
            HStack(alignment: .top, spacing: 6) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    WeekDay(date: day.0, dot: day.1)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// "Shield ready" (13pt, blue, shield icon; 28pt to see, 48pt to touch). Tapping toggles a dark
/// card just above it. Used this week it reads "Shield used this week" in muted grey, and the
/// card says when the next one comes. The card does not take space: it is drawn over whatever is
/// above the button.
///
/// `cardMaxWidth` is the room the button's row has: the card is 290pt wide, or that if it is less.
struct ShieldButton: View {
    let ready: Bool
    let open: Bool
    let onToggle: () -> Void
    let cardMaxWidth: Double

    static let cardWidth = 290.0

    var body: some View {
        let color = ready ? D.shieldBlue : D.muted
        let label = ready ? HomeCopy.shieldReady : HomeCopy.shieldUsed
        Button(action: onToggle) {
            HStack(alignment: .center, spacing: 5) {
                Icon(DaybreakIcons.Shield, tint: color).frame(width: 14, height: 14)
                KeptText(label, style: DaybreakType.caption, color: color, fontWeight: .bold, maxLines: 1)
            }
            .frame(minWidth: 48, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(HomePress(shape: Rectangle()))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(open ? "Expanded" : "Collapsed")
        .accessibilityHint(open ? "Close" : "Explain")
        .testTag("home_shield")
        .overlay(alignment: .topLeading) {
            // No size in the layout; drawn so its bottom sits 8pt above the button's 28pt visual.
            Color.clear.frame(width: 0, height: 0).overlay(alignment: .bottomLeading) {
                if open {
                    ShieldCard(ready: ready)
                        .frame(width: min(cardMaxWidth, Self.cardWidth), alignment: .leading)
                        .fixedSize()
                        .offset(y: 10 - 8)
                }
            }
        }
    }
}

private struct ShieldCard: View {
    let ready: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .circular)
        VStack(alignment: .leading, spacing: 0) {
            KeptText(HomeCopy.shieldCardTitle, style: DaybreakType.bodySmall, color: D.cream, fontWeight: .bold)
            Spacer().frame(height: 4)
            KeptText(ready ? HomeCopy.shieldCardReady : HomeCopy.shieldCardUsed, style: DaybreakType.bodySmall, color: D.cream)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(D.ink, in: shape)
        .clipShape(shape)
        // Android's 12dp elevation in ink at 25%: a soft shadow that falls below the card.
        .shadow(color: D.ink.opacity(0.09), radius: 10, x: 0, y: 6)
        .accessibilityElement(children: .combine)
        .testTag("home_shield_card")
    }
}
