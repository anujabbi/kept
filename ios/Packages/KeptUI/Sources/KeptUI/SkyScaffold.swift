// Port of core/ui/SkyScaffold.kt.

import SwiftUI

/// The hill's geometry (spec, The hill): an ellipse 120pt wider than the screen (60pt overhang
/// each side) with a 48pt vertical radius, whose shape reaches `seamOverlap` below the sky's
/// bottom edge so no sky colour can show at the seam at any density.
public enum Hill {
    public static let overhang = 60.0
    public static let radius = 48.0
    public static let seamOverlap = 4.0

    /// The hill's crest sits this far above the sky's bottom edge.
    public static let rise = radius + seamOverlap

    /// The hill for a sky `skyHeightPx` tall in a box `width` × `height`: an elliptic arc on
    /// `(-overhang, crest, width + overhang, crest + 2 × radius)`, filled to the bottom.
    public static func path(width: Double, height: Double, skyHeightPx: Double, overhangPx: Double, radiusPx: Double, overlapPx: Double) -> Path {
        let crest = skyHeightPx - overlapPx - radiusPx
        let oval = CGRect(x: -overhangPx, y: crest, width: width + 2 * overhangPx, height: 2 * radiusPx)
        var path = Path()
        path.move(to: CGPoint(x: -overhangPx, y: oval.midY))
        // The top half of the oval, left to right: Android's arc from 180° sweeping 180°.
        path.addCurve(
            to: CGPoint(x: oval.midX, y: oval.minY),
            control1: CGPoint(x: oval.minX, y: oval.midY - Self.kappa * oval.height / 2),
            control2: CGPoint(x: oval.midX - Self.kappa * oval.width / 2, y: oval.minY)
        )
        path.addCurve(
            to: CGPoint(x: oval.maxX, y: oval.midY),
            control1: CGPoint(x: oval.midX + Self.kappa * oval.width / 2, y: oval.minY),
            control2: CGPoint(x: oval.maxX, y: oval.midY - Self.kappa * oval.height / 2)
        )
        path.addLine(to: CGPoint(x: width + overhangPx, y: height))
        path.addLine(to: CGPoint(x: -overhangPx, y: height))
        path.closeSubpath()
        return path
    }

    /// The control-point distance that makes a cubic curve follow a quarter ellipse.
    private static let kappa = 0.5522847498307936
}

/// A Daybreak screen: a `sky` band `skyHeight` tall running under the status bar, a `ground`
/// hill over its bottom edge, and the page below.
///
/// - `skyContent` is drawn on the sky and under the hill, so the hill hides whatever reaches
///   below the crest (Sprig's lower body). It is not inset; use `statusBarsPadding()` inside.
///   It is laid out from the sky's top left corner, like an Android `Box`.
/// - `content` starts at the sky's bottom edge, on the ground colour, stacked from the leading
///   edge like an Android `Column`.
/// - Sky and ground colour changes animate over 700ms (`keptTween`), or snap with reduce motion.
/// - Status bar icons follow `lightContent`: light on dark skies, dark elsewhere. Nil, the
///   default, is `SkyRamp.prefersLightContent(sky)`.
///
/// The scaffold fills the space it is given and never reads the safe area: `skyHeight` counts
/// from the scaffold's own top edge, which is the top of the screen under
/// `enableDaybreakEdgeToEdge()`.
public struct SkyScaffold<SkyContent: View, Content: View>: View {
    private let sky: Color
    private let skyHeight: Double
    private let ground: Color
    private let lightContent: Bool
    private let skyContent: SkyContent
    private let content: Content
    @Environment(\.localReduceMotion) private var reduceMotion

    public init(
        sky: Color,
        skyHeight: Double,
        ground: Color = DaybreakColors.cream,
        lightContent: Bool? = nil,
        @ViewBuilder skyContent: () -> SkyContent = { EmptyView() },
        @ViewBuilder content: () -> Content = { EmptyView() }
    ) {
        self.sky = sky
        self.skyHeight = skyHeight
        self.ground = ground
        self.lightContent = lightContent ?? SkyRamp.prefersLightContent(sky)
        self.skyContent = skyContent()
        self.content = content()
    }

    public var body: some View {
        let fade = keptTween(reduceMotion: reduceMotion, durationMillis: Motion.skyMs)
        ZStack(alignment: .topLeading) {
            Rectangle().fill(ground).animation(fade, value: ground)
            Rectangle().fill(sky).animation(fade, value: sky).frame(height: skyHeight)
            ZStack(alignment: .topLeading) { skyContent }
                .frame(maxWidth: .infinity, minHeight: skyHeight, maxHeight: skyHeight, alignment: .topLeading)
            HillShape(skyHeight: skyHeight).fill(ground).animation(fade, value: ground).allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.top, skyHeight)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .statusBarIcons(light: lightContent)
    }
}

/// The hill as a shape, so its fill colour animates.
private struct HillShape: Shape {
    let skyHeight: Double

    func path(in rect: CGRect) -> Path {
        Hill.path(width: rect.width, height: rect.height, skyHeightPx: skyHeight, overhangPx: Hill.overhang, radiusPx: Hill.radius, overlapPx: Hill.seamOverlap)
    }
}
