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
