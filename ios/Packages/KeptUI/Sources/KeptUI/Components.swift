// Port of core/ui/Components.kt.

import SwiftUI

/// Material's button paddings, which the Android buttons take as their default `contentPadding`.
public enum ButtonDefaults {
    /// 24pt sides, 8pt above and below.
    public static let ContentPadding = EdgeInsets(top: 8, leading: 24, bottom: 8, trailing: 24)
    /// A text button's: 12pt sides, 8pt above and below.
    public static let TextButtonContentPadding = EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)
}

/// What a press looks like where Android draws a ripple: the content colour at 10% over the
/// control, for as long as the finger is down.
struct PressedOverlay<S: Shape>: ButtonStyle {
    let shape: S
    var color: Color = DaybreakColors.ink
    /// How far the drawn control sits inside its touch area, above and below.
    var verticalInset = 0.0

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay { shape.fill(color.opacity(configuration.isPressed ? 0.1 : 0)).padding(.vertical, verticalInset).allowsHitTesting(false) }
            .contentShape(Rectangle())
    }
}

extension View {
    /// Android's `border(width, color, shape)`: a line drawn inside the shape's edge.
    func innerBorder(_ shape: some Shape, _ color: Color, width: Double) -> some View {
        overlay { shape.stroke(color, lineWidth: width * 2).clipShape(shape).allowsHitTesting(false) }
    }
}

public struct KeptCard<Content: View>: View {
    private let background: Color
    private let border: Color?
    private let shape: AnyShape
    private let padding: EdgeInsets
    private let onClick: (() -> Void)?
    private let content: Content

    public init(
        background: Color = LightColors.surface2,
        border: Color? = LightColors.border,
        shape: AnyShape = AnyShape(RoundedRectangle(cornerRadius: 12, style: .circular)),
        padding: EdgeInsets = EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16),
        onClick: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.background = background
        self.border = border
        self.shape = shape
        self.padding = padding
        self.onClick = onClick
        self.content = content()
    }

    public var body: some View {
        let card = VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding)
            .background(background, in: shape)
            .innerBorder(shape, border ?? .clear, width: border == nil ? 0 : 1)
            .clipShape(shape)
        if let onClick {
            Button(action: onClick) { card }.buttonStyle(PressedOverlay(shape: shape))
        } else {
            card
        }
    }
}

/// Daybreak primary button (`A18-Parts`): 56pt, fully round, ink fill, cream 17/700 text.
/// Disabled is a `#B9B4CC` fill with the same cream text. `contentPadding` narrows the sides for
/// two buttons side by side on a narrow screen (Recap). `containerColor` is ink except where a
/// design dims the button while it stays enabled (onboarding's "Continue without the lock").
/// `icon` sits 8pt before the text at 18pt ("Add a habit", `A8-Habits`).
public struct PrimaryButton: View {
    private let text: String
    private let onClick: () -> Void
    private let enabled: Bool
    private let textStyle: KeptTextStyle
    private let contentPadding: EdgeInsets
    private let containerColor: Color
    private let icon: ImageVector?
    private let contentColor: Color

    public init(
        text: String,
        onClick: @escaping () -> Void,
        enabled: Bool = true,
        textStyle: KeptTextStyle = DaybreakType.button,
        contentPadding: EdgeInsets = ButtonDefaults.ContentPadding,
        containerColor: Color = DaybreakColors.ink,
        icon: ImageVector? = nil,
        contentColor: Color = DaybreakColors.cream
    ) {
        self.text = text
        self.onClick = onClick
        self.enabled = enabled
        self.textStyle = textStyle
        self.contentPadding = contentPadding
        self.containerColor = containerColor
        self.icon = icon
        self.contentColor = contentColor
    }

    public var body: some View {
        let d = DaybreakColors.self
        let ink = enabled ? contentColor : d.cream
        Button(action: onClick) {
            ButtonLabel(text: text, textStyle: textStyle, color: ink, icon: icon, gap: 8)
                .padding(contentPadding)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(enabled ? containerColor : d.disabled, in: Capsule(style: .circular))
        }
        .buttonStyle(PressedOverlay(shape: Capsule(style: .circular), color: ink))
        .disabled(!enabled)
    }
}

/// Daybreak secondary button (`A18-Parts`): 56pt, fully round, 2pt ink outline, ink text.
public struct SecondaryButton: View {
    private let text: String
    private let onClick: () -> Void
    private let enabled: Bool
    private let icon: ImageVector?
    private let contentPadding: EdgeInsets

    public init(
        text: String,
        onClick: @escaping () -> Void,
        enabled: Bool = true,
        icon: ImageVector? = nil,
        contentPadding: EdgeInsets = ButtonDefaults.ContentPadding
    ) {
        self.text = text
        self.onClick = onClick
        self.enabled = enabled
        self.icon = icon
        self.contentPadding = contentPadding
    }

    public var body: some View {
        let d = DaybreakColors.self
        let ink = enabled ? d.ink : d.disabled
        Button(action: onClick) {
            ButtonLabel(text: text, textStyle: DaybreakType.button, color: ink, icon: icon, gap: 8)
                .padding(contentPadding)
                .frame(maxWidth: .infinity, minHeight: 56)
                .innerBorder(Capsule(style: .circular), ink, width: 2)
        }
        .buttonStyle(PressedOverlay(shape: Capsule(style: .circular), color: d.ink))
        .disabled(!enabled)
    }
}

/// An optional icon, then centred text: what sits inside a button.
struct ButtonLabel: View {
    let text: String
    let textStyle: KeptTextStyle
    let color: Color
    let icon: ImageVector?
    let gap: Double
    var iconSize = 18.0
    /// False for an icon that keeps its own colours (the Google mark).
    var tintsIcon = true

    var body: some View {
        HStack(alignment: .center, spacing: gap) {
            if let icon { Icon(icon, tint: tintsIcon ? color : nil).frame(width: iconSize, height: iconSize) }
            KeptText(text, style: textStyle, color: color, textAlign: .center)
        }
    }
}

/// Daybreak quiet button (`A18-Parts`): text only, 16/700, muted by default, 48pt tall. Disabled it
/// reads in `disabledColor` (the break screen's waiting "Unlock anyway" uses `#6E6A88`).
public struct QuietButton: View {
    private let text: String
    private let onClick: () -> Void
    private let color: Color
    private let enabled: Bool
    private let disabledColor: Color

    public init(
        text: String,
        onClick: @escaping () -> Void,
        color: Color = DaybreakColors.muted,
        enabled: Bool = true,
        disabledColor: Color = DaybreakColors.disabled
    ) {
        self.text = text
        self.onClick = onClick
        self.color = color
        self.enabled = enabled
        self.disabledColor = disabledColor
    }

    public var body: some View {
        let ink = enabled ? color : disabledColor
        Button(action: onClick) {
            KeptText(text, style: DaybreakType.rowTitle, color: ink, textAlign: .center)
                .padding(ButtonDefaults.TextButtonContentPadding)
                .frame(minWidth: 58, minHeight: 48)
        }
        .buttonStyle(PressedOverlay(shape: Capsule(style: .circular), color: ink))
        .disabled(!enabled)
    }
}

public struct Pill: View {
    private let text: String
    private let background: Color
    private let foreground: Color
    private let icon: ImageVector?

    public init(text: String, background: Color = LightColors.amber50, foreground: Color = LightColors.amber800, icon: ImageVector? = nil) {
        self.text = text
        self.background = background
        self.foreground = foreground
        self.icon = icon
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 0) {
            if let icon {
                Icon(icon, tint: foreground).frame(width: 13, height: 13)
                Spacer().frame(width: 5)
            }
            KeptText(text, style: KeptTypography.labelMedium.copy(fontWeight: .semiBold), color: foreground)
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(background, in: Capsule(style: .circular))
    }
}

public struct SectionLabel: View {
    private let text: String
    private let trailing: String?

    public init(text: String, trailing: String? = nil) {
        self.text = text
        self.trailing = trailing
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 0) {
            KeptText(text, style: KeptTypography.bodySmall, color: LightColors.textSecondary)
            Spacer(minLength: 0)
            if let trailing { KeptText(trailing, style: KeptTypography.bodySmall, color: LightColors.textMuted) }
        }
        .frame(maxWidth: .infinity)
    }
}

public struct ScreenTitle: View {
    private let title: String
    private let subtitle: String?

    public init(title: String, subtitle: String? = nil) {
        self.title = title
        self.subtitle = subtitle
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            KeptText(title, style: KeptTypography.headlineSmall, color: LightColors.textPrimary)
            if let subtitle {
                Spacer().frame(height: 4)
                KeptText(subtitle, style: KeptTypography.bodyMedium, color: LightColors.textSecondary)
            }
        }
    }
}

public struct ThinProgress: View {
    private let fraction: Double
    private let color: Color
    private let track: Color
    private let height: Double
    @Environment(\.localReduceMotion) private var reduceMotion

    public init(fraction: Double, color: Color = LightColors.purple400, track: Color = LightColors.surface0, height: Double = 5) {
        self.fraction = fraction
        self.color = color
        self.track = track
        self.height = height
    }

    public var body: some View {
        let f = min(max(fraction, 0), 1)
        Capsule(style: .circular).fill(track)
            .frame(maxWidth: .infinity).frame(height: height)
            .overlay(alignment: .leading) {
                GeometryReader { geometry in
                    Capsule(style: .circular).fill(color).frame(width: geometry.size.width * f, height: height)
                }
            }
            .clipShape(Capsule(style: .circular))
            .animation(keptTween(reduceMotion: reduceMotion, durationMillis: 500), value: f)
    }
}

public struct KeyValueRow: View {
    private let key: String
    private let value: String
    private let valueColor: Color
    private let divider: Bool

    public init(key: String, value: String, valueColor: Color = LightColors.textPrimary, divider: Bool = true) {
        self.key = key
        self.value = value
        self.valueColor = valueColor
        self.divider = divider
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                KeptText(key, style: KeptTypography.bodyMedium, color: LightColors.textSecondary)
                Spacer(minLength: 0)
                KeptText(value, style: KeptTypography.bodyMedium.copy(fontWeight: .semiBold), color: valueColor)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            if divider { Rectangle().fill(LightColors.border).frame(maxWidth: .infinity).frame(height: 1) }
        }
    }
}

public struct InfoBox: View {
    private let text: String
    private let icon: ImageVector?
    private let background: Color
    private let foreground: Color

    public init(text: String, icon: ImageVector? = nil, background: Color = LightColors.surface1, foreground: Color = LightColors.textSecondary) {
        self.text = text
        self.icon = icon
        self.background = background
        self.foreground = foreground
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 0) {
            if let icon {
                // An 18pt box whose top 1pt is padding, so the icon is drawn 17pt high.
                Icon(icon, tint: foreground).frame(width: 18, height: 17).padding(.top, 1)
                Spacer().frame(width: 10)
            }
            KeptText(text, style: KeptTypography.bodySmall, color: foreground)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background, in: RoundedRectangle(cornerRadius: 10, style: .circular))
    }
}

/// A row of seven squares, oldest first.
public struct WeekDots: View {
    private let days: [DayDot]
    private let color: Color
    private let size: Double

    public init(days: [DayDot], color: Color, size: Double = 22) {
        self.days = days
        self.color = color
        self.size = size
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, d in
                let shape = RoundedRectangle(cornerRadius: 6, style: .circular)
                let background: Color = switch d {
                case .done: color
                case .shielded: color.opacity(0.35)
                case .missed: LightColors.surface0
                case .unprotected: .clear
                case .future: LightColors.surface0.opacity(0.5)
                case .today: .clear
                }
                // Hollow, not red: a day the lock was off is KEPT's failure, and it costs nothing (issue #2).
                let ring: Color? = switch d {
                case .unprotected: LightColors.textMuted
                case .today: color
                default: nil
                }
                shape.fill(background)
                    .frame(width: size, height: size)
                    .innerBorder(shape, ring ?? .clear, width: ring == nil ? 0 : 1.5)
            }
        }
    }
}

public enum DayDot: CaseIterable, Sendable {
    case done, shielded, missed, unprotected, future, today
}

public struct Avatar: View {
    private let initials: String
    private let size: Double
    private let background: Color
    private let foreground: Color

    public init(initials: String, size: Double = 40, background: Color = LightColors.blue50, foreground: Color = LightColors.blue800) {
        self.initials = initials
        self.size = size
        self.background = background
        self.foreground = foreground
    }

    public var body: some View {
        KeptText(initials, style: KeptTypography.labelLarge.copy(fontWeight: .bold), color: foreground)
            .frame(width: size, height: size)
            .background(background, in: Circle())
            .clipShape(Circle())
    }
}

public struct Selectable<Content: View>: View {
    private let selected: Bool
    private let onClick: () -> Void
    private let shape: AnyShape
    private let padding: EdgeInsets
    private let content: Content
    @Environment(\.localReduceMotion) private var reduceMotion

    public init(
        selected: Bool,
        onClick: @escaping () -> Void,
        shape: AnyShape = AnyShape(RoundedRectangle(cornerRadius: 10, style: .circular)),
        padding: EdgeInsets = EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14),
        @ViewBuilder content: () -> Content
    ) {
        self.selected = selected
        self.onClick = onClick
        self.shape = shape
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        let c = LightColors
        Button(action: onClick) {
            HStack(alignment: .center, spacing: 0) { content }
                .padding(padding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(selected ? c.blue50.opacity(0.35) : c.surface2, in: shape)
                .overlay {
                    // The border colour eases between the two states; its width does not.
                    shape.stroke(selected ? c.blue400 : c.border, lineWidth: selected ? 4 : 2)
                        .animation(reduceMotion ? nil : Self.colorSpring, value: selected)
                        .clipShape(shape).allowsHitTesting(false)
                }
                .clipShape(shape)
        }
        .buttonStyle(PressedOverlay(shape: shape))
    }

    /// Android's default colour animation: a critically damped spring of stiffness 1500.
    private static var colorSpring: Animation { .interpolatingSpring(mass: 1, stiffness: 1500, damping: 2 * 1500.0.squareRoot()) }
}

public struct Centered<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        ZStack(alignment: .center) { content }.frame(maxWidth: .infinity)
    }
}

public struct MutedText: View {
    private let text: String
    private let align: TextAlign

    public init(text: String, align: TextAlign = .start) {
        self.text = text
        self.align = align
    }

    public var body: some View {
        KeptText(text, style: KeptTypography.bodySmall, color: LightColors.textMuted, textAlign: align)
    }
}
