import SwiftUI

extension EnvironmentValues {
    /// True while a view is being drawn to an image (the render checks set it). `ImageRenderer`
    /// draws nothing inside a `ScrollView`, so `KeptScroll` then lays its content out in place.
    @Entry public var keptStaticRender: Bool = false
}

/// A vertical scroll view whose content is offered the full width, like an Android
/// `Column(Modifier.verticalScroll(…))` or the body of a `LazyColumn`.
///
/// Under `EnvironmentValues.keptStaticRender` it does not scroll: the content sits at the top and
/// is cut off at the bottom edge, which is what a scroll view shows before anyone scrolls it.
public struct KeptScroll<Content: View>: View {
    private let content: Content
    @Environment(\.keptStaticRender) private var staticRender

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        if staticRender {
            Color.clear
                .overlay(alignment: .top) { content.frame(maxWidth: .infinity, alignment: .topLeading).fixedSize(horizontal: false, vertical: true) }
                .clipped()
        } else {
            ScrollView(.vertical) { content.frame(maxWidth: .infinity, alignment: .topLeading) }
        }
    }
}
