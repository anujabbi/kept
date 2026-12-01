// Port of core/ui/SystemBars.kt.

import SwiftUI

/// The system bar heights of the window, as Android's `WindowInsets.statusBars` and
/// `WindowInsets.navigationBars`: the status bar (or Dynamic Island) inset at the top and the
/// home indicator inset at the bottom. Read with `@Environment(\.windowInsets)`.
public struct WindowInsets: Equatable, Sendable {
    public var statusBars: Double
    public var navigationBars: Double

    public init(statusBars: Double = 0, navigationBars: Double = 0) {
        self.statusBars = statusBars
        self.navigationBars = navigationBars
    }
}

extension EnvironmentValues {
    /// The window's system bar insets under `enableDaybreakEdgeToEdge()`; zero without it (and in
    /// render tests, unless a test sets it).
    @Entry public var windowInsets = WindowInsets()
}

extension View {
    /// Edge to edge, as on Android: the view fills the whole screen, under the status bar and
    /// the home indicator, and the two insets are handed down in `EnvironmentValues.windowInsets`
    /// for `statusBarsPadding()`, `navigationBarsPadding()` and the screens that place a sky by
    /// hand. The app applies it once, to its root view. The keyboard still pushes content up.
    public func enableDaybreakEdgeToEdge() -> some View { modifier(EdgeToEdge()) }

    /// Padding the height of the status bar on top.
    public func statusBarsPadding() -> some View { modifier(BarPadding(edge: .top)) }

    /// Padding the height of the home indicator at the bottom.
    public func navigationBarsPadding() -> some View { modifier(BarPadding(edge: .bottom)) }

    /// Asks for light (true) or dark (false) status bar icons while this view is on screen. See
    /// `StatusBarIconsKey` for how requests combine and what the app does with them.
    public func statusBarIcons(light: Bool) -> some View { preference(key: StatusBarIconsKey.self, value: light) }
}

/// Asks for light (true) or dark (false) status bar icons while it is in the view tree. It draws
/// nothing and takes no space, but a stack still spaces around it: put it in a `ZStack` or a
/// background, or use `View.statusBarIcons(light:)`, the same request as a modifier.
public struct StatusBarIcons: View {
    private let light: Bool

    public init(light: Bool) { self.light = light }

    public var body: some View {
        Color.clear.frame(width: 0, height: 0).statusBarIcons(light: light)
    }
}

/// The status bar request of the screen on show. A package cannot set the status bar, so the
/// request travels up as a preference and the app shell applies it
/// (`onPreferenceChange(StatusBarIconsKey.self)`).
///
/// The newest request wins: of two views asking at once (a screen over another, or the one
/// coming in during a transition) the later one in the view tree decides. With no request the
/// value is nil and the icons are dark, as on a cream page.
public struct StatusBarIconsKey: PreferenceKey {
    public static let defaultValue: Bool? = nil

    public static func reduce(value: inout Bool?, nextValue: () -> Bool?) {
        if let next = nextValue() { value = next }
    }

    /// What the status bar shows for a preference value: light icons only when the newest
    /// request asks for them.
    public static func lightIcons(_ value: Bool?) -> Bool { value ?? false }
}

private struct EdgeToEdge: ViewModifier {
    /// The bottom inset while no keyboard is up. With a keyboard the safe area's bottom is the
    /// keyboard's height, which is not the home indicator's.
    @State private var restingBottom = 0.0

    /// No home indicator inset is this tall, and every keyboard is taller.
    private static let keyboardCut = 100.0

    func body(content: Content) -> some View {
        GeometryReader { geometry in
            let bottom = geometry.safeAreaInsets.bottom
            content
                .environment(\.windowInsets, WindowInsets(
                    statusBars: geometry.safeAreaInsets.top,
                    navigationBars: bottom < Self.keyboardCut ? bottom : restingBottom
                ))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea(.container, edges: .all)
                .onChange(of: bottom, initial: true) { _, new in
                    if new < Self.keyboardCut { restingBottom = new }
                }
        }
    }
}

private struct BarPadding: ViewModifier {
    let edge: VerticalEdge
    @Environment(\.windowInsets) private var insets

    func body(content: Content) -> some View {
        switch edge {
        case .top: content.padding(.top, insets.statusBars)
        case .bottom: content.padding(.bottom, insets.navigationBars)
        }
    }
}
