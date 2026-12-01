import KeptUI
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

extension Dependencies {
    /// What Android's `ShareCard.share(ctx, content)` does before the chooser opens: draws the
    /// card, writes it as a PNG and reports `share_card_generated`. Hand the result to
    /// `shareSheet(item:)`. Nil when the card could not be drawn or written, and then nothing is
    /// reported.
    @MainActor
    public func shareCard(_ content: ShareCard.Content) -> ShareCard.Item? {
        let analytics = analytics
        return try? ShareCard.share(content: content) { event in analytics.capture(event: event) }
    }
}

extension View {
    /// Shows the system share sheet with the card's image and its text while `item` is set, and
    /// clears `item` when the sheet goes away. On a Mac it shows nothing.
    public func shareSheet(item: Binding<ShareCard.Item?>) -> some View {
        #if canImport(UIKit)
        sheet(isPresented: Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })) {
            if let shared = item.wrappedValue { ShareSheet(item: shared) }
        }
        #else
        self
        #endif
    }
}

#if canImport(UIKit)
/// The system share sheet (`UIActivityViewController`) for a share card: the PNG file and the
/// text that goes with it, as Android's chooser is handed `EXTRA_STREAM` and `EXTRA_TEXT`.
///
/// It is a sheet's content: present it with `shareSheet(item:)`, or from a `sheet` of your own.
public struct ShareSheet: View {
    private let item: ShareCard.Item

    public init(item: ShareCard.Item) { self.item = item }

    public var body: some View {
        ActivityView(item: item)
            .ignoresSafeArea()
            // The height the system gives its own share sheet: half the screen, pulled up to all of it.
            .presentationDetents([.medium, .large])
    }
}

private struct ActivityView: UIViewControllerRepresentable {
    let item: ShareCard.Item

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [item.file, item.text], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif
