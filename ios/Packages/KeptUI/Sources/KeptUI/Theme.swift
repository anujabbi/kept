// Port of core/ui/Theme.kt.

import SwiftUI

/// The colour names screens used before Daybreak, each pointing at the closest Daybreak token
/// (see DECISIONS.md). Later Daybreak stories move each screen onto `DaybreakColors` directly
/// as they re-lay it out; new code uses `DaybreakColors`, not these.
public struct KeptColors: Equatable, Sendable {
    public let surface2: Color
    public let surface1: Color
    public let surface0: Color
    public let textPrimary: Color
    public let textSecondary: Color
    public let textMuted: Color
    public let border: Color
    public let borderStrong: Color
    public let purple50: Color
    public let purple100: Color
    public let purple200: Color
    public let purple400: Color
    public let purple600: Color
    public let purple900: Color
    public let teal50: Color
    public let teal600: Color
    public let teal900: Color
    public let green50: Color
    public let green400: Color
    public let green600: Color
    public let amber50: Color
    public let amber800: Color
    public let blue50: Color
    public let blue400: Color
    public let blue800: Color
    public let pink100: Color
    public let danger: Color
    public let dangerSoft: Color
    public let ink: Color
    public let onInk: Color

    public init(
        surface2: Color, surface1: Color, surface0: Color,
        textPrimary: Color, textSecondary: Color, textMuted: Color,
        border: Color, borderStrong: Color,
        purple50: Color, purple100: Color, purple200: Color, purple400: Color, purple600: Color, purple900: Color,
        teal50: Color, teal600: Color, teal900: Color,
        green50: Color, green400: Color, green600: Color,
        amber50: Color, amber800: Color,
        blue50: Color, blue400: Color, blue800: Color,
        pink100: Color,
        danger: Color, dangerSoft: Color,
        ink: Color, onInk: Color
    ) {
        self.surface2 = surface2
        self.surface1 = surface1
        self.surface0 = surface0
        self.textPrimary = textPrimary
        self.textSecondary = textSecondary
        self.textMuted = textMuted
        self.border = border
        self.borderStrong = borderStrong
        self.purple50 = purple50
        self.purple100 = purple100
        self.purple200 = purple200
        self.purple400 = purple400
        self.purple600 = purple600
        self.purple900 = purple900
        self.teal50 = teal50
        self.teal600 = teal600
        self.teal900 = teal900
        self.green50 = green50
        self.green400 = green400
        self.green600 = green600
        self.amber50 = amber50
        self.amber800 = amber800
        self.blue50 = blue50
        self.blue400 = blue400
        self.blue800 = blue800
        self.pink100 = pink100
        self.danger = danger
        self.dangerSoft = dangerSoft
        self.ink = ink
        self.onInk = onInk
    }
}

private typealias D = DaybreakColors

public let LightColors = KeptColors(
    surface2: D.white, surface1: D.cream, surface0: D.line,
    textPrimary: D.ink, textSecondary: D.muted, textMuted: D.faint,
    border: D.lineSoft, borderStrong: D.field,
    purple50: D.purpleTint, purple100: D.purpleTrack, purple200: D.purpleDone,
    purple400: D.purple, purple600: D.purple, purple900: D.purpleInk,
    // Daybreak has no teal: the old teal "success" colours become its green.
    teal50: D.greenTint, teal600: D.green, teal900: D.greenInk,
    green50: D.greenTint, green400: D.greenBright, green600: D.green,
    amber50: D.amberTint, amber800: D.amberInk,
    blue50: D.shieldTint, blue400: D.shieldBlue, blue800: D.shieldBlue,
    // Only the confetti uses it: Sprig's flower pink, until the Sprig story replaces both.
    pink100: Color(argb: 0xFFFF_8FB0),
    danger: D.danger, dangerSoft: D.dangerTint,
    ink: D.ink, onInk: D.cream
)

extension EnvironmentValues {
    /// Android's `LocalKeptColors`. KEPT is light only, so nothing ever sets another value;
    /// `KeptTheme.colors` reads the same constant without a view.
    @Entry public var keptColors: KeptColors = LightColors
}

public let Mono = Font.Design.monospaced

/// Bricolage Grotesque, cut at the 14pt optical size, for text up to about 20sp.
public let Bricolage = FontFamily([
    .medium: .medium,
    .semiBold: .semibold,
    .bold: .bold,
    .extraBold: .extrabold,
])

/// Bricolage Grotesque ExtraBold at the 40pt optical size, for display, headline and timer.
public let BricolageDisplay = FontFamily([.extraBold: .displayExtrabold])

/// The spec's type roles (Design tokens, Type). Sentence case everywhere; never all caps.
public enum DaybreakType {
    public static let display = KeptTextStyle(fontFamily: BricolageDisplay, fontSize: 52, lineHeight: 52 * 0.96, fontWeight: .extraBold, letterSpacing: .em(-0.03))
    public static let headline = KeptTextStyle(fontFamily: BricolageDisplay, fontSize: 40, lineHeight: 40, fontWeight: .extraBold, letterSpacing: .em(-0.02))
    public static let pageTitle = KeptTextStyle(fontFamily: BricolageDisplay, fontSize: 34, lineHeight: 34 * 1.02, fontWeight: .extraBold, letterSpacing: .em(-0.02))
    public static let section = KeptTextStyle(fontFamily: Bricolage, fontSize: 18, lineHeight: 24, fontWeight: .bold)
    public static let rowTitle = KeptTextStyle(fontFamily: Bricolage, fontSize: 16, lineHeight: 21, fontWeight: .bold)
    public static let body = KeptTextStyle(fontFamily: Bricolage, fontSize: 15, lineHeight: 21, fontWeight: .medium)
    public static let bodySmall = KeptTextStyle(fontFamily: Bricolage, fontSize: 14, lineHeight: 14 * 1.4, fontWeight: .medium)
    public static let caption = KeptTextStyle(fontFamily: Bricolage, fontSize: 13, lineHeight: 18, fontWeight: .medium)
    public static let smallLabel = KeptTextStyle(fontFamily: Bricolage, fontSize: 12, lineHeight: 16, fontWeight: .bold)
    public static let button = KeptTextStyle(fontFamily: Bricolage, fontSize: 17, lineHeight: 22, fontWeight: .bold)
    public static let tab = KeptTextStyle(fontFamily: Bricolage, fontSize: 13, lineHeight: 16, fontWeight: .bold)
    /// 84sp with tabular figures, so the countdown does not jitter.
    public static let timer = KeptTextStyle(fontFamily: BricolageDisplay, fontSize: 84, lineHeight: 84, fontWeight: .extraBold, letterSpacing: .em(-0.03), fontFeatureSettings: "tnum")
}

/// The Material styles existing screens use, unchanged in size so no screen re-flows, now in
/// Bricolage Grotesque. Regular (400) is not bundled, so those styles use Medium (500), the
/// spec's body weight.
public enum KeptTypography {
    public static let headlineMedium = KeptTextStyle(fontFamily: Bricolage, fontSize: 26, lineHeight: 32, fontWeight: .extraBold, letterSpacing: .sp(-0.5))
    public static let headlineSmall = KeptTextStyle(fontFamily: Bricolage, fontSize: 22, lineHeight: 28, fontWeight: .extraBold, letterSpacing: .sp(-0.3))
    public static let titleLarge = KeptTextStyle(fontFamily: Bricolage, fontSize: 18, lineHeight: 24, fontWeight: .bold)
    public static let titleMedium = KeptTextStyle(fontFamily: Bricolage, fontSize: 16, lineHeight: 22, fontWeight: .bold)
    public static let titleSmall = KeptTextStyle(fontFamily: Bricolage, fontSize: 15, lineHeight: 20, fontWeight: .semiBold)
    public static let bodyLarge = KeptTextStyle(fontFamily: Bricolage, fontSize: 15, lineHeight: 22, fontWeight: .medium)
    public static let bodyMedium = KeptTextStyle(fontFamily: Bricolage, fontSize: 14, lineHeight: 20, fontWeight: .medium)
    public static let bodySmall = KeptTextStyle(fontFamily: Bricolage, fontSize: 13, lineHeight: 18, fontWeight: .medium)
    public static let labelLarge = KeptTextStyle(fontFamily: Bricolage, fontSize: 14, lineHeight: 20, fontWeight: .semiBold)
    public static let labelMedium = KeptTextStyle(fontFamily: Bricolage, fontSize: 12, lineHeight: 16, fontWeight: .semiBold)
    public static let labelSmall = KeptTextStyle(fontFamily: Bricolage, fontSize: 11, lineHeight: 14, fontWeight: .semiBold)
}

/// The Material shape scale, as corner radii in points.
public enum KeptShapes {
    public static let extraSmall = RoundedRectangle(cornerRadius: 8, style: .circular)
    public static let small = RoundedRectangle(cornerRadius: 8, style: .circular)
    public static let medium = RoundedRectangle(cornerRadius: 12, style: .circular)
    public static let large = RoundedRectangle(cornerRadius: 16, style: .circular)
    public static let extraLarge = RoundedRectangle(cornerRadius: 26, style: .circular)
}

/// The only theme. KEPT is light only (spec, owner decision 9): it never reads the system dark
/// mode setting, so a phone in dark mode still renders the light theme.
///
/// It gives the views inside the light colour scheme, purple as the control tint, and
/// `KeptTypography.bodyLarge` as the style of a `Text` that sets none.
///
/// `reduceMotion` defaults to the system setting; tests pass it explicitly. Views read it with
/// `@Environment(\.localReduceMotion)`.
public struct KeptTheme<Content: View>: View {
    private let reduceMotion: Bool?
    private let content: Content

    public init(reduceMotion: Bool? = nil, @ViewBuilder content: () -> Content) {
        self.reduceMotion = reduceMotion
        self.content = content()
    }

    public var body: some View {
        content
            .modifier(DefaultTextStyle(style: KeptTypography.bodyLarge))
            .tint(DaybreakColors.purple)
            .environment(\.colorScheme, .light)
            .environment(\.keptColors, LightColors)
            .transformEnvironment(\.keptReduceMotionOverride) { if let reduceMotion { $0 = reduceMotion } }
    }
}

extension KeptTheme where Content == EmptyView {
    /// `KeptTheme.colors`, as the Android screens write it.
    public static var colors: KeptColors { LightColors }
}

/// The font and line spacing of a `Text` that sets no style of its own.
private struct DefaultTextStyle: ViewModifier {
    let style: KeptTextStyle
    @Environment(\.keptFontScale) private var fontScale

    func body(content: Content) -> some View {
        let plan = TextLayoutPlan(style, fontScale: fontScale, engine: .current)
        content.font(Font(plan.font)).tracking(plan.tracking).lineSpacing(plan.lineSpacing)
    }
}
