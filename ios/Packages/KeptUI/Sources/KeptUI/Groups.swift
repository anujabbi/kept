// Port of core/ui/Groups.kt.

import KeptCore
import SwiftUI

// Grouped rows (`A7-Settings`, `A15-History`): a section label, then a white radius-22 card with
// a 1.5pt `lineSoft` border whose rows are split by 1.5pt rules.

private typealias D = DaybreakColors
private let cardRadius = 22.0
private let rule = 1.5

extension View {
    /// One row of a card that a lazy list draws row by row (`A12` app rows, `A15` history rows):
    /// the row clips to its part of the radius-22 card, fills it white, and draws its part of the
    /// border plus the rule above it when it is not the `first`.
    public func cardSegment(first: Bool, last: Bool) -> some View {
        let top = first ? cardRadius : 0
        let bottom = last ? cardRadius : 0
        let shape = UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top, style: .circular)
        return background(D.white)
            .overlay {
                Canvas { context, size in
                    // The card's outline, extended past this row's ends where the card goes on;
                    // the canvas clips it to the row.
                    let extTop = first ? 0 : cardRadius * 2
                    let extBottom = last ? 0 : cardRadius * 2
                    let outline = CGRect(x: rule / 2, y: rule / 2 - extTop, width: size.width - rule, height: size.height - rule + extTop + extBottom)
                    context.stroke(Path(roundedRect: outline, cornerRadius: cardRadius - rule / 2, style: .circular), with: .color(D.lineSoft), lineWidth: rule)
                    if !first {
                        var line = Path()
                        line.move(to: CGPoint(x: 0, y: rule / 2))
                        line.addLine(to: CGPoint(x: size.width, y: rule / 2))
                        context.stroke(line, with: .color(D.lineSoft), lineWidth: rule)
                    }
                }
                .allowsHitTesting(false)
            }
            .clipShape(shape)
    }

    /// Draws the 1.5pt rule above a row that is not the first in its card.
    public func ruleAbove(_ show: Bool) -> some View {
        background(alignment: .top) {
            if show { Rectangle().fill(D.lineSoft).frame(height: rule).allowsHitTesting(false) }
        }
    }
}

/// A group: its `title` (15/700, muted, 4pt in) and the card, 8pt apart. No title, no label.
public struct RowGroup<Content: View>: View {
    private let title: String?
    private let content: Content

    public init(title: String?, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                KeptText(title, style: DaybreakType.body.copy(fontWeight: .bold), color: D.muted).padding(.horizontal, 4)
            }
            let shape = RoundedRectangle(cornerRadius: cardRadius, style: .circular)
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(D.white, in: shape)
                .innerBorder(shape, D.lineSoft, width: rule)
                .clipShape(shape)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private let titleStyle = DaybreakType.rowTitle
private let hintStyle = DaybreakType.caption.copy(lineHeight: 13 * 1.35)
private let valueStyle = DaybreakType.body.copy(fontWeight: .semiBold)

/// How a row's value is drawn: muted text, or a coloured status with a dot ("All set").
public struct RowValue: Equatable, Sendable {
    public let text: String
    public let color: Color
    public let dot: Color?

    public init(text: String, color: Color = DaybreakColors.muted, dot: Color? = nil) {
        self.text = text
        self.color = color
        self.dot = dot
    }
}

/// A row that opens something (`A7-Settings`): at least 56pt, 16pt sides; the title 16/700 with
/// an optional hint 13/500 under it, the value 15/600 on the right, then an 18pt chevron. The
/// value sits beside the title only when `SettingsRowFit` says it fits; otherwise under it. A nil
/// `value` leaves the title, hint and chevron ("Rate KEPT", #270).
public struct ValueRow: View {
    private let title: String
    private let value: RowValue?
    private let onClick: () -> Void
    private let hint: String?
    private let first: Bool
    private let tag: String?
    @Environment(\.keptFontScale) private var fontScale

    public init(title: String, value: RowValue?, onClick: @escaping () -> Void, hint: String? = nil, first: Bool = false, tag: String? = nil) {
        self.title = title
        self.value = value
        self.onClick = onClick
        self.hint = hint
        self.first = first
        self.tag = tag
    }

    public var body: some View {
        let style = value?.dot != nil ? valueStyle.copy(fontWeight: .bold) : valueStyle
        Button(action: onClick) {
            Group {
                if let value {
                    // The first layout that fits is used: side by side wants `sideBySideWidth`,
                    // which is the least inner width `SettingsRowFit.sideBySide` accepts.
                    ViewThatFits(in: .horizontal) {
                        layout(side: true, value: value, style: style)
                            .frame(minWidth: 0, idealWidth: sideBySideWidth(style), maxWidth: .infinity, alignment: .leading)
                        layout(side: false, value: value, style: style).frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    // Nothing to place: the two layouts are the same one.
                    layout(side: true, value: nil, style: style).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .ruleAbove(!first)
        }
        .buttonStyle(PressedOverlay(shape: Rectangle()))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(tag ?? "")
    }

    private func layout(side: Bool, value: RowValue?, style: KeptTextStyle) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                KeptText(title, style: titleStyle, color: D.ink).accessibilityIdentifier(tag.map { "\($0)_title" } ?? "")
                if let hint { KeptText(hint, style: hintStyle, color: D.muted) }
                if !side, let value { valueText(value, style).padding(.top, 2) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if side, let value { valueText(value, style) }
            Icon(DaybreakIcons.Chevron, tint: D.faint).frame(width: 18, height: 18)
        }
    }

    private func valueText(_ value: RowValue, _ style: KeptTextStyle) -> some View {
        HStack(alignment: .center, spacing: 6) {
            if let dot = value.dot { Circle().fill(dot).frame(width: 8, height: 8) }
            KeptText(value.text, style: style, color: value.color, softWrap: false, maxLines: 1).fixedSize()
                .accessibilityIdentifier(tag.map { "\($0)_value" } ?? "")
        }
    }

    /// The narrowest row, inside its padding, in which the value still sits beside the title.
    private func sideBySideWidth(_ style: KeptTextStyle) -> Double {
        let widths = rowWidths(style)
        return max(widths.title, widths.hintWord) + 12 + widths.trailing
    }

    /// The measures `SettingsRowFit.sideBySide` takes: the title on one line, the hint's longest
    /// word, and the value with its dot, the gap before the chevron and the chevron (the chevron
    /// alone when there is no value).
    func rowWidths(_ style: KeptTextStyle) -> (title: Double, hintWord: Double, trailing: Double) {
        let hintWord = hint?.split(separator: " ").map { hintStyle.width(text: String($0), fontScale: fontScale) }.max() ?? 0
        let trailing = value.map { style.width(text: $0.text, fontScale: fontScale) + ($0.dot != nil ? 14 : 0) + 12 + 18 } ?? 18
        return (titleStyle.width(text: title, fontScale: fontScale), hintWord, trailing)
    }
}

/// A row that is a switch (`A7-Settings`): the whole row toggles, VoiceOver reads it as a switch
/// with its title, hint and "On" / "Off". At least 56pt; the text column has 10pt above and
/// below so a two-line hint keeps clear of the rules.
public struct SwitchRow: View {
    private let title: String
    private let hint: String?
    private let checked: Bool
    private let onCheckedChange: (Bool) -> Void
    private let first: Bool
    private let tag: String?

    public init(title: String, hint: String?, checked: Bool, onCheckedChange: @escaping (Bool) -> Void, first: Bool = false, tag: String? = nil) {
        self.title = title
        self.hint = hint
        self.checked = checked
        self.onCheckedChange = onCheckedChange
        self.first = first
        self.tag = tag
    }

    public var body: some View {
        Button(action: { onCheckedChange(!checked) }) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    KeptText(title, style: titleStyle, color: D.ink)
                    if let hint { KeptText(hint, style: hintStyle, color: D.muted) }
                }
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                KeptSwitch(checked: checked, onCheckedChange: nil)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .ruleAbove(!first)
        }
        .buttonStyle(PressedOverlay(shape: Rectangle()))
        .accessibilityElement(children: .combine)
        .accessibilityValue(switchState(checked))
        .accessibilityAddTraits(.isToggle)
        .accessibilityIdentifier(tag ?? "")
    }
}
