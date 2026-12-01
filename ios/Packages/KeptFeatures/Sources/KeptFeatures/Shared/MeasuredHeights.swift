import CoreText
import KeptUI
import SwiftUI

/// A page whose layout depends on how tall some of its own parts come out: a headline that may
/// wrap, a card that grows with the font.
///
/// An Android screen writes `Modifier.onSizeChanged { px = it.height }` into a remembered state and
/// lays out a second time. Here the parts are laid out unseen first (`probes`, each marked with
/// `measuredHeight(_:)` and given the width it will have on the page), and `content` is built from
/// their heights in the same pass. Nothing waits for a second layout, so the first frame is
/// already right, and so is a view drawn once to an image.
///
/// The probes are not drawn, cannot be touched and are hidden from VoiceOver.
struct MeasuringHeights<ID: Hashable & Sendable, Probes: View, Content: View>: View {
    private let probes: Probes
    private let content: ([ID: Double]) -> Content

    init(@ViewBuilder probes: () -> Probes, @ViewBuilder content: @escaping ([ID: Double]) -> Content) {
        self.probes = probes()
        self.content = content
    }

    var body: some View {
        ZStack(alignment: .topLeading) { probes }
            // `hidden()`, not a clear opacity with `accessibilityHidden`: only this keeps the
            // probes' texts out of the accessibility tree (checked in the Simulator).
            .hidden()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .overlayPreferenceValue(MeasuredHeightsKey<ID>.self) { heights in content(heights) }
    }
}

extension View {
    /// Android's `testTag` on a layout: names this container for UI tests and leaves the names
    /// of what is inside it alone. A plain `accessibilityIdentifier` on a stack is handed down to
    /// every element in it, over their own.
    func containerIdentifier(_ identifier: String) -> some View {
        accessibilityElement(children: .contain).accessibilityIdentifier(identifier)
    }

    /// Reports this view's height, at the height it wants for the width it was given, to the
    /// `MeasuringHeights` around it.
    func measuredHeight<ID: Hashable & Sendable>(_ id: ID) -> some View {
        fixedSize(horizontal: false, vertical: true)
            .background {
                GeometryReader { geometry in
                    Color.clear.preference(key: MeasuredHeightsKey<ID>.self, value: [id: geometry.size.height])
                }
            }
    }
}

private struct MeasuredHeightsKey<ID: Hashable & Sendable>: PreferenceKey {
    static var defaultValue: [ID: Double] { [:] }

    static func reduce(value: inout [ID: Double], nextValue: () -> [ID: Double]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// Android lays out on whole pixels and turns a measured height back into dp rounded up
/// (`ceil(px.toDp())`), so a page asks for at least the room it needs. The same two steps for a
/// height in points on a screen with `scale` pixels to the point.
struct PixelGrid: Equatable, Sendable {
    let scale: Double

    init(_ scale: Double) { self.scale = scale > 0 ? scale : 1 }

    /// `roundToPx()`: a length in points as whole pixels.
    func px(_ points: Double) -> Int { Int((points * scale).rounded()) }

    /// `ceil(px.toDp())`: whole points that hold `px` pixels.
    func dp(_ px: Int) -> Int { Int((Double(px) / scale).rounded(.up)) }

    /// A length in points moved onto the pixel grid.
    func snapped(_ points: Double) -> Double { Double(px(points)) / scale }

    /// The height in whole pixels Android gives a text in `style` that came out `height` points
    /// tall here. Android puts a whole number of pixels between two baselines (the line height
    /// rounded up) and rounds the font's ascent and descent; `KeptText` spaces its lines exactly.
    /// Over a few lines the two drift more than a pixel apart, which is enough to move a layout
    /// that steps in whole points after the text.
    func textPx(height: Double, style: KeptTextStyle, fontScale: Double) -> Int {
        let font = style.ctFont(fontScale: fontScale)
        let ascent = Double(CTFontGetAscent(font))
        let descent = Double(CTFontGetDescent(font) + CTFontGetLeading(font))
        let lineHeight = style.scaledLineHeight(fontScale: fontScale)
        guard lineHeight > 0, height > 0 else { return px(height) }
        let lines = max(1, Int(((height - ascent - descent) / lineHeight).rounded()) + 1)
        return (lines - 1) * Int((lineHeight * scale).rounded(.up)) + px(ascent) + px(descent)
    }
}
