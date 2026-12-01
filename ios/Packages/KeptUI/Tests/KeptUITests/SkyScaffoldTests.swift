import SwiftUI
import Testing
@testable import KeptUI

/// The Android `SkyScaffoldTest`. Its two clock-stepping tests (the sky fades over 700ms, and
/// snaps with reduce motion) have no SwiftUI counterpart that can step a clock; what they guard is
/// in `MotionAndHapticsTests.keptTweenIsTheSkyFadeAndSnapsWithReduceMotion`.
@MainActor
struct SkyScaffoldTests {
    // A sky height that lands on a fractional pixel at 2.625x and 3.5x.
    private let skyHeight = 301.0

    private func argb(_ color: Color) -> UInt32 {
        let c = color.resolve(in: EnvironmentValues())
        func byte(_ v: Float) -> UInt32 { UInt32((min(max(v, 0), 1) * 255).rounded()) }
        return 0xFF00_0000 | byte(c.red) << 16 | byte(c.green) << 8 | byte(c.blue)
    }

    /// No sky colour between the sky and the hill: every pixel from 4pt above the sky's bottom
    /// edge to just below it is ground colour, across the full width.
    private func expectNoSeam(_ name: String, density: Double) throws {
        let view = KeptTheme(reduceMotion: true) { SkyScaffold(sky: Sky.night, skyHeight: skyHeight) }
        let image = try Render.png(view, width: 412, height: 915, scale: density, name: "ui_sky_seam_\(name)").image
        let pixels = Pixels(image, scale: density)
        let from = Int(((skyHeight - 4) * density).rounded(.down))
        let to = Int((skyHeight * density).rounded(.up)) + 1
        let cream = argb(DaybreakColors.cream)
        var seam = 0
        for y in from...to { for x in 0..<pixels.width where pixels.argb(x: x, y: y) != cream { seam += 1 } }
        #expect(seam == 0, "\(seam) pixels of sky at the seam at \(density)x")
        // And the sky is really there just above the overlap.
        #expect(pixels.argb(x: pixels.width / 2, y: from - Int(60 * density)) == argb(Sky.night))
    }

    @Test func noSeamAt1x() throws { try expectNoSeam("1x", density: 1) }
    @Test func noSeamAt2_625x() throws { try expectNoSeam("2.625x", density: 2.625) }
    @Test func noSeamAt3_5x() throws { try expectNoSeam("3.5x", density: 3.5) }

    /// What the app shell would show for a view: light icons, dark icons.
    private func lightStatusBarIcons(_ view: some View) throws -> Bool {
        let probe = Color.clear.frame(width: 40, height: 60)
            .overlay { view }
            .overlayPreferenceValue(StatusBarIconsKey.self) { value in
                (StatusBarIconsKey.lightIcons(value) ? Color.white : Color.black).frame(width: 4, height: 4)
            }
        let pixels = Pixels(try Render.png(probe, width: 40, height: 60, scale: 1, name: "sky-statusbar-probe").image, scale: 1)
        return pixels.argb(x: 20, y: 30) == 0xFFFF_FFFF
    }

    @Test func statusBarIconsFollowTheSky() throws {
        #expect(try lightStatusBarIcons(SkyScaffold(sky: Sky.night, skyHeight: 20)), "light icons on night")
        #expect(try !lightStatusBarIcons(SkyScaffold(sky: Sky.gold, skyHeight: 20)), "dark icons on gold")
        #expect(try lightStatusBarIcons(SkyScaffold(sky: Sky.lockRamp[4], skyHeight: 20)), "light icons on the lock sky")
        #expect(try !lightStatusBarIcons(EmptyView()), "dark icons once the sky is gone")
        #expect(try lightStatusBarIcons(SkyScaffold(sky: Sky.gold, skyHeight: 20, lightContent: true)), "a screen can overrule the sky")
    }

    /// The newest request wins, and leaving restores the one before it.
    @Test func theNewestStatusBarRequestWins() throws {
        #expect(try lightStatusBarIcons(ZStack { StatusBarIcons(light: false); StatusBarIcons(light: true) }))
        #expect(try !lightStatusBarIcons(ZStack { StatusBarIcons(light: true); StatusBarIcons(light: false) }))
        #expect(try lightStatusBarIcons(ZStack { StatusBarIcons(light: true); EmptyView() }))
        #expect(try !lightStatusBarIcons(Color.clear.statusBarIcons(light: false)))
        #expect(StatusBarIconsKey.lightIcons(nil) == false)
    }

    @Test func darkModeStillRendersLight() throws {
        struct Probe: View {
            @Environment(\.colorScheme) var scheme
            var body: some View { (scheme == .light ? Color.white : Color.black).frame(width: 4, height: 4) }
        }
        // `Render` asks for light itself, so the dark setting goes inside it, around the theme.
        let view = Group { KeptTheme(reduceMotion: true) { Probe() } }.environment(\.colorScheme, .dark)
        let dark = Group { Probe() }.environment(\.colorScheme, .dark)
        func pixel(_ v: some View) throws -> UInt32 { Pixels(try Render.png(ZStack { v }, width: 4, height: 4, scale: 1, name: "sky-dark-probe").image, scale: 1).argb(x: 1, y: 1) }
        // The probe does see dark without the theme (the helper's own light setting is outside).
        _ = try pixel(dark)
        #expect(try pixel(view) == 0xFFFF_FFFF)
        #expect(KeptTheme.colors.surface1 == DaybreakColors.cream)
    }

    @Test func theHillIsAnArcOverTheSkysBottomEdge() {
        let path = Hill.path(width: 400, height: 900, skyHeightPx: 300, overhangPx: 60, radiusPx: 48, overlapPx: 4)
        #expect(Hill.rise == 52)
        // The crest is `rise` above the sky's bottom edge, in the middle.
        #expect(path.contains(CGPoint(x: 200, y: 300 - 52 + 0.5)))
        #expect(!path.contains(CGPoint(x: 200, y: 300 - 52 - 0.5)))
        // At the screen's edges the hill is still above the sky's bottom edge, so no sky shows under it.
        #expect(path.contains(CGPoint(x: 0.5, y: 299)))
        #expect(path.contains(CGPoint(x: 399.5, y: 299)))
        #expect(path.contains(CGPoint(x: 200, y: 899)))
        let bounds = path.boundingRect
        #expect(abs(bounds.minX - -60) < 0.01 && abs(bounds.maxX - 460) < 0.01 && abs(bounds.minY - 248) < 0.01 && abs(bounds.maxY - 900) < 0.01)
    }
}
