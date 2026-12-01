// Port of core/ui/Parts.kt.

import SwiftUI

// The Daybreak shared parts, ported from `docs/design/daybreak/A18-Parts.dc.html` (banners,
// habit rows, the empty row), `Main.dc.html` (tab bar), `A7-Settings.dc.html` (switch) and
// `A9-Habit-edit.dc.html` (chip). Buttons are in Components.swift. Every part is at least 48pt
// to touch and carries a VoiceOver label.

private typealias D = DaybreakColors

/// The smallest a tappable part may be.
private let minTouch = 48.0

/// What a control is to an assistive technology, by its Android name. It decides the VoiceOver
/// traits of the parts that take one.
public enum Role: CaseIterable, Sendable {
    case button, checkbox, `switch`, radioButton, tab, image, dropdownList
}

extension View {
    /// A CSS `border: <width> dashed <color>` with rounded corners.
    public func dashedBorder(width: Double, color: Color, radius: Double, dash: Double = 6, gap: Double = 5) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius, style: .circular)
                .strokeBorder(color, style: StrokeStyle(lineWidth: width, dash: [dash, gap]))
                .allowsHitTesting(false)
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Banners

private struct Banner<Trailing: View>: View {
    let background: Color
    let textColor: Color
    var icon: ImageVector?
    var iconTint: Color?
    var title: String?
    var titleColor: Color?
    let text: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let icon { Icon(icon, tint: iconTint ?? textColor).frame(width: 20, height: 20).padding(.top, 1) }
            VStack(alignment: .leading, spacing: 0) {
                if let title {
                    KeptText(title, style: DaybreakType.bodySmall.copy(fontWeight: .bold), color: titleColor ?? textColor)
                }
                KeptText(text, style: DaybreakType.bodySmall, color: textColor)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing.fixedSize()
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
        .background(background, in: RoundedRectangle(cornerRadius: 20, style: .circular))
    }
}

/// Red: a required permission is missing. The whole banner opens Permissions.
public struct LockOffBanner: View {
    private let message: String
    private let onFix: () -> Void

    public init(message: String, onFix: @escaping () -> Void) {
        self.message = message
        self.onFix = onFix
    }

    public var body: some View {
        Button(action: onFix) {
            Banner(background: D.dangerTint, textColor: D.dangerInk, icon: DaybreakIcons.Warning, iconTint: D.danger, title: "Lock is off", titleColor: D.danger, text: message) {
                KeptText("Fix", style: DaybreakType.bodySmall.copy(fontWeight: .extraBold), color: D.danger)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .circular))
        }
        .buttonStyle(PressedOverlay(shape: RoundedRectangle(cornerRadius: 20, style: .circular)))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Fix")
    }
}

/// The first-landing body when reminders can reach the user (`A18-Parts`).
public let firstLandingBody = "You can close the app now. Sprig keeps watch and reminds you when it matters."

/// The first-landing body when notifications are off: the reminder promise would be false, so
/// it says how to turn them on instead (issue #41).
public let firstLandingBodyNoNotifications =
    "You can close the app now. Sprig keeps watch, but reminders are off until notifications are turned on in Settings."

/// Green: once, right after onboarding. "Got it" dismisses it.
public struct FirstLandingBanner: View {
    private let onGotIt: () -> Void
    private let text: String

    public init(onGotIt: @escaping () -> Void, body: String = firstLandingBody) {
        self.onGotIt = onGotIt
        text = body
    }

    public var body: some View {
        Banner(background: D.greenTint, textColor: D.greenText, title: "That's it, you're all set.", titleColor: D.greenInk, text: text) {
            // 32pt to see, 48pt to touch.
            Button(action: onGotIt) {
                KeptText("Got it", style: DaybreakType.caption.copy(fontWeight: .bold), color: D.greenInk)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(D.white, in: Capsule(style: .circular))
                    .frame(minWidth: minTouch, minHeight: minTouch)
            }
            .buttonStyle(PressedOverlay(shape: Capsule(style: .circular), color: D.greenInk, verticalInset: 8))
            .offset(y: -8)
        }
    }
}

/// Amber: past the give-up time with habits left. Information only.
public struct TooLateBanner: View {
    public init() {}

    public var body: some View {
        Banner(background: D.amberTint, textColor: D.amberInk, icon: DaybreakIcons.Clock, iconTint: D.amber, text: "Too late for today. You can still tick these off, but today won't count.") {
            EmptyView()
        }
        .accessibilityElement(children: .combine)
    }
}

// ---------------------------------------------------------------------------------------------
// Habit rows

public enum HabitRowState: CaseIterable, Sendable {
    case toDo, done, doneLate
}

/// One habit (`A18-Parts`, 56pt rows). A tap on a to-do row ticks it, with the habit-ticked
/// haptic; a photo habit's tap is the camera's to handle, so it fires `onTick` without the
/// haptic and the caller confirms once the photo is saved. Holding a done row undoes it.
///
/// `roomy` is Home's 1 to 3 habit row (`Main`): 68pt, radius 22, a 34pt dot, a 17pt title with
/// the detail (or state) on a second line instead of on the right.
///
/// `night` is the lock screen's dark row (`A3-Lock`) on `Sky.lockGround`: a clear row with a
/// `#4A4590` border, and when done a `#3E3895` fill with a gold dot and an ink check. Done late
/// stays a clear row, like Home's grey late row: a `#A9A3DC` dot, soft title, "Too late" in gold.
public struct DaybreakHabitRow: View {
    private let title: String
    private let detail: String
    private let state: HabitRowState
    private let onTick: () -> Void
    private let onUndo: () -> Void
    private let photo: Bool
    private let roomy: Bool
    private let night: Bool
    @Environment(\.keptFontScale) private var fontScale

    public init(
        title: String,
        detail: String,
        state: HabitRowState,
        onTick: @escaping () -> Void,
        onUndo: @escaping () -> Void,
        photo: Bool = false,
        roomy: Bool = false,
        night: Bool = false
    ) {
        self.title = title
        self.detail = detail
        self.state = state
        self.onTick = onTick
        self.onUndo = onUndo
        self.photo = photo
        self.roomy = roomy
        self.night = night
    }

    private var done: Bool { state != .toDo }
    private var ink: Color { night ? D.skyTextLight : D.ink }
    private var soft: Color { night ? LockPalette.soft : D.muted }
    private var titleStyle: KeptTextStyle { roomy ? DaybreakType.rowTitle.copy(fontSize: 17, lineHeight: 22) : DaybreakType.rowTitle }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: roomy ? 22 : 18, style: .circular)
        let colors: (ground: Color, border: Color) = if night {
            state == .done ? (LockPalette.rowDone, LockPalette.rowDoneLine) : (.clear, LockPalette.rowLine)
        } else {
            switch state {
            case .toDo: (D.white, D.rowLine)
            case .done: (D.purpleTint, D.purpleDone)
            case .doneLate: (D.lateRow, D.rowLine)
            }
        }
        let row = HStack(alignment: .center, spacing: roomy ? 14 : 12) {
            dot
            if roomy {
                VStack(alignment: .leading, spacing: 0) {
                    titleText
                    trailing
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TitleBesideTrailing(gap: 12, titleMinWidth: longestWord) {
                    titleText
                    trailing
                }
            }
        }
        .padding(.horizontal, roomy ? 16 : 14).padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: roomy ? 68 : 56)
        .background(colors.ground, in: shape)
        .innerBorder(shape, colors.border, width: 2)
        .clipShape(shape)
        .contentShape(Rectangle())

        Group {
            if done {
                // A tap on a done row does nothing; holding it undoes.
                row.onLongPressGesture(perform: onUndo)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits([.isButton, .isSelected])
                    .accessibilityAction(named: "Undo", onUndo)
            } else {
                Button(action: tick) { row }
                    .buttonStyle(PressedOverlay(shape: shape, color: ink))
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(photo ? "Snap photo" : "Mark done")
            }
        }
    }

    private func tick() {
        if !photo { rememberHaptics().habitTicked() }
        onTick()
    }

    @ViewBuilder private var dot: some View {
        let size = roomy ? 34.0 : 28.0
        if !done {
            Circle().strokeBorder(night ? LockPalette.ring : D.faint, lineWidth: 2).frame(width: size, height: size)
        } else {
            let fill: Color = if night {
                state == .done ? Sky.gold : LockPalette.ring
            } else {
                state == .done ? D.purple : D.disabled
            }
            let check = roomy ? 18.0 : 15.0
            Circle().fill(fill).frame(width: size, height: size)
                .overlay { Icon(DaybreakIcons.Check, tint: night ? D.ink : D.white).frame(width: check, height: check) }
        }
    }

    private var titleText: some View {
        KeptText(title, style: titleStyle, color: state == .doneLate ? soft : ink, textDecoration: state == .done ? .lineThrough : nil, maxLines: 2, overflow: .ellipsis)
    }

    @ViewBuilder private var trailing: some View {
        if state == .done {
            KeptText(roomy ? "Done. Hold to undo" : "Done", style: DaybreakType.caption, color: soft)
        } else if state == .doneLate {
            KeptText("Too late", style: DaybreakType.caption.copy(fontWeight: .semiBold), color: night ? Sky.gold : D.amberLabel)
        } else if photo {
            let accent = night ? LockPalette.soft : D.purple
            HStack(alignment: .center, spacing: 5) {
                Icon(DaybreakIcons.Camera, tint: accent).frame(width: 16, height: 16)
                KeptText("Snap photo", style: DaybreakType.caption.copy(fontWeight: .semiBold), color: accent)
            }
        } else {
            KeptText(detail, style: DaybreakType.caption, color: soft)
        }
    }

    /// The width of the title's longest word: the least the title can be given without a word splitting.
    private var longestWord: Double {
        title.split(separator: " ").map { titleStyle.width(text: String($0), fontScale: fontScale) }.max() ?? 0
    }
}

/// A compact row's title with its detail on the right, as `A18-Parts` draws it; when the title's
/// longest word would not fit beside the detail (a large font, "Today · 30 min"), the detail goes
/// under the title instead, so no word is split (#218).
private struct TitleBesideTrailing: Layout {
    let gap: Double
    let titleMinWidth: Double

    private struct Placement {
        var size: CGSize
        var title: CGRect
        var trailing: CGRect
    }

    private func place(width: Double?, minHeight: Double, subviews: Subviews) -> Placement {
        guard subviews.count == 2 else { return Placement(size: .zero, title: .zero, trailing: .zero) }
        let title = subviews[0], trailing = subviews[1]
        let detailIdeal = trailing.sizeThatFits(.unspecified)
        guard let width, width.isFinite else {
            let t = title.sizeThatFits(.unspecified)
            let h = max(t.height, detailIdeal.height, minHeight)
            let w = t.width + gap + detailIdeal.width
            return Placement(
                size: CGSize(width: w, height: h),
                title: CGRect(x: 0, y: (h - t.height) / 2, width: t.width, height: t.height),
                trailing: CGRect(x: w - detailIdeal.width, y: (h - detailIdeal.height) / 2, width: detailIdeal.width, height: detailIdeal.height)
            )
        }
        if titleMinWidth + gap + detailIdeal.width <= width {
            let d = trailing.sizeThatFits(ProposedViewSize(width: width, height: nil))
            let titleWidth = max(0, width - d.width - gap)
            let t = title.sizeThatFits(ProposedViewSize(width: titleWidth, height: nil))
            let h = max(t.height, d.height, minHeight)
            return Placement(
                size: CGSize(width: width, height: h),
                title: CGRect(x: 0, y: (h - t.height) / 2, width: titleWidth, height: t.height),
                trailing: CGRect(x: width - d.width, y: (h - d.height) / 2, width: d.width, height: d.height)
            )
        }
        let t = title.sizeThatFits(ProposedViewSize(width: width, height: nil))
        let d = trailing.sizeThatFits(ProposedViewSize(width: width, height: nil))
        let h = max(t.height + d.height, minHeight)
        let top = (h - t.height - d.height) / 2
        return Placement(
            size: CGSize(width: width, height: h),
            title: CGRect(x: 0, y: top, width: width, height: t.height),
            trailing: CGRect(x: 0, y: top + t.height, width: d.width, height: d.height)
        )
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(width: proposal.width.map { Double($0) }, minHeight: 0, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let placement = place(width: bounds.width, minHeight: bounds.height, subviews: subviews)
        subviews[0].place(
            at: CGPoint(x: bounds.minX + placement.title.minX, y: bounds.minY + placement.title.minY),
            anchor: .topLeading, proposal: ProposedViewSize(width: placement.title.width, height: placement.title.height)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.minX + placement.trailing.minX, y: bounds.minY + placement.trailing.minY),
            anchor: .topLeading, proposal: ProposedViewSize(width: placement.trailing.width, height: placement.trailing.height)
        )
    }
}

/// No habits yet (`A18-Parts`): a dashed row that opens Add a habit.
public struct AddFirstHabitRow: View {
    private let onClick: () -> Void

    public init(onClick: @escaping () -> Void) { self.onClick = onClick }

    public var body: some View {
        AddRow(title: "Add your first habit", line: "Apps lock until it is done each day.", onClick: onClick)
    }
}

/// The dashed "add" row of `A18-Parts`: a plus tile, a title and one line under it.
public struct AddRow: View {
    private let title: String
    private let line: String
    private let onClick: () -> Void

    public init(title: String, line: String, onClick: @escaping () -> Void) {
        self.title = title
        self.line = line
        self.onClick = onClick
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .circular)
        Button(action: onClick) {
            HStack(alignment: .center, spacing: 14) {
                RoundedRectangle(cornerRadius: 14, style: .circular).fill(D.purpleTint).frame(width: 40, height: 40)
                    .overlay { Icon(DaybreakIcons.Plus, tint: D.purple).frame(width: 20, height: 20) }
                VStack(alignment: .leading, spacing: 0) {
                    KeptText(title, style: DaybreakType.rowTitle, color: D.ink)
                    KeptText(line, style: DaybreakType.caption, color: D.muted)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .dashedBorder(width: 2, color: D.ring, radius: 20)
            .clipShape(shape)
        }
        .buttonStyle(PressedOverlay(shape: shape))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

// ---------------------------------------------------------------------------------------------
// Switch and chip

/// The Daybreak switch (`A7-Settings`): a 48 × 28 track, purple on and `#CFC8E6` off, with a
/// 22pt white knob. Pass `onCheckedChange` nil when the whole row is the toggle and carries
/// the label; otherwise give it a `label` for VoiceOver.
public struct KeptSwitch: View {
    private let checked: Bool
    private let onCheckedChange: ((Bool) -> Void)?
    private let label: String?
    @Environment(\.localReduceMotion) private var reduceMotion

    public init(checked: Bool, onCheckedChange: ((Bool) -> Void)?, label: String? = nil) {
        self.checked = checked
        self.onCheckedChange = onCheckedChange
        self.label = label
    }

    public var body: some View {
        let track = Capsule(style: .circular).fill(checked ? D.purple : D.ring)
            .frame(width: 48, height: 28)
            .overlay(alignment: .topLeading) {
                Circle().fill(D.white).frame(width: 22, height: 22).offset(x: checked ? 23 : 3, y: 3)
            }
            .animation(keptTween(reduceMotion: reduceMotion, durationMillis: 200), value: checked)
        if let onCheckedChange {
            Button(action: { onCheckedChange(!checked) }) {
                track.frame(minWidth: minTouch, minHeight: minTouch).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement()
            .accessibilityLabel(label ?? "")
            .accessibilityValue(switchState(checked))
            .accessibilityAddTraits(.isToggle)
        } else {
            track
        }
    }
}

/// What VoiceOver says for a switch's state: "On" or "Off".
public func switchState(_ checked: Bool) -> String { checked ? "On" : "Off" }

/// A chip (`A9-Habit-edit` unit chips): 36pt, fully round, purple when selected and purple
/// tint when not. 48pt to touch.
public struct KeptChip: View {
    private let label: String
    private let selected: Bool
    private let onClick: () -> Void
    private let role: Role
    private let enabled: Bool

    public init(label: String, selected: Bool, onClick: @escaping () -> Void, role: Role = .radioButton, enabled: Bool = true) {
        self.label = label
        self.selected = selected
        self.onClick = onClick
        self.role = role
        self.enabled = enabled
    }

    public var body: some View {
        Button(action: onClick) {
            KeptText(label, style: DaybreakType.bodySmall.copy(fontWeight: .bold), color: selected ? D.white : D.purpleInk, maxLines: 1)
                .padding(.horizontal, 14).padding(.vertical, 6)
                .frame(minHeight: 36)
                .background(selected ? D.purple : D.purpleTint, in: Capsule(style: .circular))
                // A chip that cannot be picked right now is drawn faded; VoiceOver hears "dimmed".
                .opacity(enabled ? 1 : 0.4)
                .frame(minWidth: minTouch, minHeight: minTouch)
        }
        .buttonStyle(PressedOverlay(shape: Capsule(style: .circular), color: selected ? D.white : D.purpleInk, verticalInset: 6))
        .disabled(!enabled)
        .accessibilityAddTraits(traits)
    }

    private var traits: AccessibilityTraits {
        var traits: AccessibilityTraits = role == .tab ? [] : .isButton
        if role == .switch || role == .checkbox { traits.formUnion(.isToggle) }
        if selected { traits.formUnion(.isSelected) }
        return traits
    }
}

// ---------------------------------------------------------------------------------------------
// Tab bar

public enum KeptTab: CaseIterable, Sendable {
    case today, sprig, settings

    public var label: String {
        switch self {
        case .today: "Today"
        case .sprig: "Sprig"
        case .settings: "Settings"
        }
    }

    public var icon: ImageVector {
        switch self {
        case .today: DaybreakIcons.Today
        case .sprig: DaybreakIcons.Sprig
        case .settings: DaybreakIcons.Settings
        }
    }
}

/// The bottom tab bar (`Main`): 74pt on cream under a 1.5pt `line` border; the current tab is
/// purple, the others muted. It pads itself above the home indicator.
public struct KeptTabBar: View {
    private let selected: KeptTab?
    private let onSelect: (KeptTab) -> Void

    public init(selected: KeptTab?, onSelect: @escaping (KeptTab) -> Void) {
        self.selected = selected
        self.onSelect = onSelect
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(KeptTab.allCases, id: \.self) { tab in
                let on = tab == selected
                let ink = on ? D.purple : D.muted
                Button(action: { if !on { onSelect(tab) } }) {
                    VStack(alignment: .center, spacing: 0) {
                        Icon(tab.icon, tint: ink).frame(width: 24, height: 24)
                        Spacer().frame(height: 4)
                        KeptText(tab.label, style: DaybreakType.tab, color: ink, maxLines: 1)
                    }
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 74)
                }
                .buttonStyle(PressedOverlay(shape: Rectangle()))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .frame(maxWidth: .infinity, minHeight: 74)
        .navigationBarsPadding()
        .padding(.top, 1.5)
        .background(alignment: .top) { Rectangle().fill(D.line).frame(height: 1.5) }
        .background(D.cream)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }
}
