// Port of core/ui/PromiseCards.kt.

import SwiftUI

// The habit cards of onboarding's habit step (`A10-Onb-Habits`, #205), shared with Settings →
// Your promises (#236), which is built to look like it.

private typealias D = DaybreakColors

/// What a tap on a `PromiseCard` does: the Android `action` modifier, which is either
/// `Modifier.clickable(role = Role.Button, onClickLabel = …, onClick = …)` or
/// `Modifier.toggleable(value = …, role = Role.Checkbox, onValueChange = …)`.
public enum PromiseCardAction {
    /// The card is a button. `onClickLabel` is what VoiceOver says a tap does ("Change").
    case clickable(onClickLabel: String?, onClick: () -> Void)
    /// The card is a checkbox showing `value`; a tap asks for the other value.
    case toggleable(value: Bool, onValueChange: (Bool) -> Void)
}

/// A habit card: at least 64pt, radius 20, a 2pt ring; picked is purple pale with a purple ring.
/// A 40pt purple-tint icon tile, the `title` (16/700) over its `detail` (13/500 muted) and an
/// optional `chip` under them, then `trailing` (onboarding's check, Your promises' chevron).
/// `action` makes the card a toggle or a button; `tag` names it, and `{tag}_title` and
/// `{tag}_detail` its two lines.
public struct PromiseCard<Chip: View, Trailing: View>: View {
    private let icon: ImageVector
    private let title: String
    private let detail: String
    private let action: PromiseCardAction
    private let tag: String
    private let picked: Bool
    private let chip: Chip?
    private let trailing: Trailing

    public init(
        icon: ImageVector,
        title: String,
        detail: String,
        action: PromiseCardAction,
        tag: String,
        picked: Bool = false,
        @ViewBuilder chip: () -> Chip,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.icon = icon
        self.title = title
        self.detail = detail
        self.action = action
        self.tag = tag
        self.picked = picked
        self.chip = chip()
        self.trailing = trailing()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .circular)
        HStack(alignment: .center, spacing: 14) {
            RoundedRectangle(cornerRadius: 14, style: .circular).fill(D.purpleTint).frame(width: 40, height: 40)
                .overlay { Icon(icon, tint: D.purple).frame(width: 20, height: 20) }
            VStack(alignment: .leading, spacing: 0) {
                KeptText(title, style: DaybreakType.rowTitle, color: D.ink).accessibilityIdentifier("\(tag)_title")
                KeptText(detail, style: DaybreakType.caption, color: D.muted).accessibilityIdentifier("\(tag)_detail")
                if let chip { chip }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        // The card itself is the button, behind its content, so a chip with its own tap keeps it.
        .background {
            Button(action: tap) { shape.fill(picked ? D.purplePale : D.white) }
                .buttonStyle(PressedOverlay(shape: shape))
                .accessibilityHidden(true)
        }
        .innerBorder(shape, picked ? D.purple : D.lineSoft, width: 2)
        .clipShape(shape)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(traits)
        .accessibilityAction(.default, tap)
        .accessibilityHint(hint)
        .accessibilityIdentifier(tag)
    }

    private func tap() {
        switch action {
        case .clickable(_, let onClick): onClick()
        case .toggleable(let value, let onValueChange): onValueChange(!value)
        }
    }

    private var traits: AccessibilityTraits {
        switch action {
        case .clickable: .isButton
        case .toggleable(let value, _): value ? [.isToggle, .isSelected] : .isToggle
        }
    }

    private var hint: String {
        if case .clickable(let label?, _) = action { label } else { "" }
    }
}

extension PromiseCard where Chip == EmptyView {
    /// A card with no chip.
    public init(
        icon: ImageVector,
        title: String,
        detail: String,
        action: PromiseCardAction,
        tag: String,
        picked: Bool = false,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.icon = icon
        self.title = title
        self.detail = detail
        self.action = action
        self.tag = tag
        self.picked = picked
        chip = nil
        self.trailing = trailing()
    }
}

/// The how-often chip (#205): "Every day" or "4 days a week", a white pill with a purple ring and
/// a chevron, in a 48pt tall box. With `onClick` it is its own button and VoiceOver reads
/// `description` once; without, a tap reaches the card under it and VoiceOver reads the label
/// with the card.
public struct CadenceChip: View {
    private let label: String
    private let tag: String
    private let onClick: (() -> Void)?
    private let description: String?

    public init(label: String, tag: String, onClick: (() -> Void)? = nil, description: String? = nil) {
        self.label = label
        self.tag = tag
        self.onClick = onClick
        self.description = description
    }

    public var body: some View {
        let pill = HStack(alignment: .center, spacing: 4) {
            KeptText(label, style: DaybreakType.caption.copy(fontWeight: .bold), color: D.purpleInk)
            Icon(DaybreakIcons.Chevron, tint: D.purpleInk).frame(width: 14, height: 14).rotationEffect(.degrees(90))
        }
        .padding(EdgeInsets(top: 5, leading: 12, bottom: 5, trailing: 8))
        .background(D.white, in: Capsule(style: .circular))
        .innerBorder(Capsule(style: .circular), D.purpleDone, width: 1.5)
        .frame(minWidth: 48, minHeight: 48, alignment: .leading)
        if let onClick {
            Button(action: onClick) { pill.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                // One label, read once: the visible "4 days a week" would otherwise be read again after it.
                .accessibilityElement()
                .accessibilityLabel(description ?? label)
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier(tag)
        } else {
            pill.allowsHitTesting(false).accessibilityIdentifier(tag)
        }
    }
}

/// "Add your own" or "Add a habit": a 64pt dashed row with a white plus tile.
public struct DashedAddRow: View {
    private let label: String
    private let tag: String
    private let onClick: () -> Void

    public init(label: String, tag: String, onClick: @escaping () -> Void) {
        self.label = label
        self.tag = tag
        self.onClick = onClick
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .circular)
        Button(action: onClick) {
            HStack(alignment: .center, spacing: 14) {
                RoundedRectangle(cornerRadius: 14, style: .circular).fill(D.white).frame(width: 40, height: 40)
                    .overlay { Icon(DaybreakIcons.Plus, tint: D.purple).frame(width: 20, height: 20) }
                KeptText(label, style: DaybreakType.rowTitle, color: D.ink)
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .dashedBorder(width: 2, color: D.ring, radius: 20)
            .clipShape(shape)
        }
        .buttonStyle(PressedOverlay(shape: shape))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(tag)
    }
}
