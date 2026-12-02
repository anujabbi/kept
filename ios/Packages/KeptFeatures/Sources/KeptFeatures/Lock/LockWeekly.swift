// Port of feature/lock/LockWeekly.kt.

import KeptCore
import KeptUI
import SwiftUI

// The weekly variant of the lock screen (issue #165, Lock screen; weekly goals mockup 3), shown
// when a weekly goal's must-do session is the only thing holding the lock. What it says is worked
// out by `WeeklyLockScreen` in KeptCore; this file only draws it, inside `LockScreen`'s frame.

private typealias D = DaybreakColors

/// The "Weekly goal" chip over the headline: a lock and the words on a translucent pill.
struct WeeklyChip: View {
    @Environment(\.keptFontScale) private var fontScale

    private nonisolated static let style = DaybreakType.caption.copy(fontWeight: .bold)

    var body: some View {
        // The lock is as tall as 13sp of text, so it grows with the font.
        let icon = FontScaling.points(sp: 13, fontScale: fontScale)
        HStack(alignment: .center, spacing: 6) {
            Icon(DaybreakIcons.Lock, tint: LockPalette.soft).frame(width: icon, height: icon)
            KeptText(WeeklyLockCopy.chip, style: Self.style, color: LockPalette.soft, maxLines: 1)
        }
        .padding(.horizontal, 12).padding(.vertical, 4)
        .frame(minHeight: 30)
        .background(LockPalette.chip, in: Capsule(style: .circular))
        .accessibilityIdentifier("lock_weekly_chip")
    }

    /// The chip's height in pixels, as Android measures it.
    nonisolated static func heightPx(_ grid: LockPixelGrid) -> Int {
        let icon = grid.px(FontScaling.points(sp: 13, fontScale: grid.fontScale))
        return max(grid.px(30), max(icon, grid.textPx(WeeklyLockCopy.chip, style, width: nil)) + 2 * grid.px(4))
    }
}

/// The least height the week keeps: its "This week" header.
private let pageMin = 56.0

/// Below the hill: "This week" with "{activity} · {done} of {target}", the Su–Sa strip and its
/// legend, today's row and the hint, then the footer rule and the gold "Mark today's {activity}
/// done", which sits right over "Break the lock" (which never scrolls).
///
/// The week scrolls inside the room the sky and the buttons leave, so the gold button, the way
/// out, stays in view. It keeps at least `pageMin`; only when even that and the button do not
/// fit (a small screen, a large font and a long activity) do the two scroll together. Tapping
/// today's row marks the session done, as the button does.
struct WeeklyPage: View {
    let w: WeeklyLockScreen
    let rule: Color
    let onDone: () -> Void

    var body: some View {
        GeometryReader { geometry in
            KeptScroll {
                RestLayout(viewport: geometry.size.height, least: pageMin, rest: 0) {
                    KeptScroll { Week(w: w, onDone: onDone) }
                        .scrollBounceBehavior(.basedOnSize)
                    VStack(spacing: 0) {
                        Rectangle().fill(rule).frame(height: 1.5)
                        WeeklyDoneButton(text: w.button, onClick: onDone)
                            .padding(EdgeInsets(top: 12, leading: 20, bottom: 0, trailing: 20))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

private struct Week: View {
    let w: WeeklyLockScreen
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SpaceBetweenFlow(lineSpacing: 2) {
                KeptText(WeeklyLockCopy.section, style: DaybreakType.section, color: D.skyTextLight)
                    .accessibilityAddTraits(.isHeader)
                KeptText(w.summary, style: DaybreakType.bodySmall, color: LockPalette.soft, fontWeight: .semiBold, textAlign: .end)
                    .accessibilityIdentifier("lock_weekly_summary")
            }
            .padding(EdgeInsets(top: 2, leading: 24, bottom: 12, trailing: 24))
            HStack(alignment: .top, spacing: 6) {
                ForEach(Array(w.days.enumerated()), id: \.offset) { _, day in
                    StripDay(day: day).frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 24)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("lock_weekly_strip")
            Flow(spacing: 14, lineSpacing: 6) {
                Legend(text: WeeklyLockCopy.legendDone) { Circle().fill(D.streakGold) }
                Legend(text: WeeklyLockCopy.legendSkipped) {
                    Circle().fill(LockPalette.rule).overlay { Circle().strokeBorder(LockPalette.rowLine, lineWidth: 1.5) }
                }
                Legend(text: WeeklyLockCopy.legendToday) { Color.clear.dashedBorder(width: 1.5, color: Sky.gold, radius: 5, dash: 2, gap: 2) }
                Legend(text: WeeklyLockCopy.legendComingUp) { Circle().strokeBorder(LockPalette.rowLine, lineWidth: 1.5) }
            }
            .padding(EdgeInsets(top: 12, leading: 24, bottom: 0, trailing: 24))
            .accessibilityHidden(true)
            .accessibilityIdentifier("lock_weekly_legend")
            VStack(alignment: .leading, spacing: 0) {
                DaybreakHabitRow(title: w.activity, detail: w.todayDetail, state: .toDo, onTick: onDone, onUndo: {}, night: true)
                    .accessibilityIdentifier("lock_weekly_today")
                if let hint = w.hint {
                    KeptText(hint, style: DaybreakType.caption, color: LockPalette.ring)
                        .padding(EdgeInsets(top: 12, leading: 4, bottom: 0, trailing: 4))
                        .accessibilityIdentifier("lock_weekly_hint")
                }
            }
            .padding(EdgeInsets(top: 28, leading: 20, bottom: 0, trailing: 20))
        }
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityIdentifier("lock_weekly_page")
    }
}

/// One day of the strip on the night ground: a 34pt circle over "Su" to "Sa"; VoiceOver hears the day and its state.
private struct StripDay: View {
    let day: WeeklyCardDay

    var body: some View {
        VStack(alignment: .center, spacing: 5) {
            circle
                .frame(width: 34, height: 34)
                .accessibilityIdentifier("lock_weekly_day_\(tag)")
            KeptText(
                day.label, style: DaybreakType.smallLabel, color: day.isToday ? Sky.gold : LockPalette.soft,
                fontWeight: day.isToday ? .extraBold : .semiBold, softWrap: false, maxLines: 1
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day.spoken)
    }

    private var tag: String {
        switch day.state {
        case .done: "done"
        case .skipped: "skipped"
        case .today: "today"
        case .comingUp: "coming_up"
        case .notCounted: "not_counted"
        }
    }

    @ViewBuilder private var circle: some View {
        switch day.state {
        case .done:
            Circle().fill(D.streakGold).overlay { Icon(DaybreakIcons.Check, tint: D.ink).frame(width: 16, height: 16) }
        case .skipped:
            Circle().fill(LockPalette.rule)
                .overlay { Circle().strokeBorder(LockPalette.rowLine, lineWidth: 2) }
                .overlay { RoundedRectangle(cornerRadius: 2, style: .circular).fill(LockPalette.dash).frame(width: 10, height: 2.5) }
        case .today:
            Color.clear.dashedBorder(width: 2, color: Sky.gold, radius: 17, dash: 4, gap: 3)
        case .comingUp:
            Circle().strokeBorder(LockPalette.rowLine, lineWidth: 2)
        // Neither a ring nor a fill: the goal did not count this day.
        case .notCounted:
            Color.clear.overlay { Circle().fill(LockPalette.rowLine).frame(width: 6, height: 6) }
        }
    }
}

/// One entry of the strip's legend: a 10pt swatch and its word.
private struct Legend<Swatch: View>: View {
    let text: String
    @ViewBuilder let swatch: Swatch

    var body: some View {
        HStack(alignment: .center, spacing: 5) {
            swatch.frame(width: 10, height: 10)
            KeptText(text, style: DaybreakType.smallLabel, color: LockPalette.ring, fontWeight: .semiBold, maxLines: 1)
        }
    }
}

/// "Mark today's {activity} done": the one gold button on the night ground, with a tick.
struct WeeklyDoneButton: View {
    let text: String
    let onClick: () -> Void

    var body: some View {
        PrimaryButton(text: text, onClick: onClick, containerColor: Sky.gold, icon: DaybreakIcons.Check, contentColor: D.ink)
            .accessibilityIdentifier("lock_weekly_done")
    }
}

/// The headline's clauses kept whole: "4 days left," and "4 to go." each on its own line when they fit.
func wholeClauses(_ headline: String) -> String {
    headline.components(separatedBy: ", ").map { $0.replacingOccurrences(of: " ", with: String(WeeklyLockCopy.nbsp)) }.joined(separator: ", ")
}

/// Compose's `FlowRow` with `SpaceBetween` for two children: side by side when both fit, the
/// second at the far end and at the bottom of the line; else one under the other, `lineSpacing`
/// apart, each from the leading edge.
private struct SpaceBetweenFlow: Layout {
    var lineSpacing: Double

    private struct Placement {
        var size: CGSize
        var first: CGRect
        var second: CGRect
    }

    private func place(_ width: Double?, _ subviews: Subviews) -> Placement {
        guard subviews.count == 2 else { return Placement(size: .zero, first: .zero, second: .zero) }
        let offer = ProposedViewSize(width: width.map { CGFloat($0) }, height: nil)
        let a = subviews[0].sizeThatFits(offer)
        let b = subviews[1].sizeThatFits(offer)
        guard let width else {
            let h = max(a.height, b.height)
            return Placement(
                size: CGSize(width: a.width + b.width, height: h),
                first: CGRect(origin: .zero, size: a), second: CGRect(x: a.width, y: h - b.height, width: b.width, height: b.height)
            )
        }
        if a.width + b.width <= width {
            let h = max(a.height, b.height)
            return Placement(
                size: CGSize(width: width, height: h),
                first: CGRect(origin: .zero, size: a), second: CGRect(x: width - b.width, y: h - b.height, width: b.width, height: b.height)
            )
        }
        return Placement(
            size: CGSize(width: width, height: a.height + lineSpacing + b.height),
            first: CGRect(origin: .zero, size: a), second: CGRect(x: 0, y: a.height + lineSpacing, width: b.width, height: b.height)
        )
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(proposal.width.map { Double($0) }, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let p = place(Double(bounds.width), subviews)
        for (subview, rect) in zip(subviews, [p.first, p.second]) {
            subview.place(at: CGPoint(x: bounds.minX + rect.minX, y: bounds.minY + rect.minY), anchor: .topLeading, proposal: ProposedViewSize(rect.size))
        }
    }
}

/// Compose's `FlowRow` with spaced children: each line takes every child that fits, `spacing`
/// apart, and the lines are `lineSpacing` apart.
private struct Flow: Layout {
    var spacing: Double
    var lineSpacing: Double

    private func place(_ width: Double?, _ subviews: Subviews) -> (size: CGSize, origins: [CGPoint]) {
        var origins: [CGPoint] = []
        var x = 0.0, y = 0.0, lineHeight = 0.0, widest = 0.0
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: width.map { CGFloat($0) }, height: nil))
            if let width, x > 0, x + Double(size.width) > width {
                x = 0
                y += lineHeight + lineSpacing
                lineHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += Double(size.width)
            widest = max(widest, x)
            x += spacing
            lineHeight = max(lineHeight, Double(size.height))
        }
        return (CGSize(width: width ?? widest, height: y + lineHeight), origins)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(proposal.width.map { Double($0) }, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let origins = place(Double(bounds.width), subviews).origins
        for (subview, origin) in zip(subviews, origins) {
            subview.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), anchor: .topLeading, proposal: .unspecified)
        }
    }
}
