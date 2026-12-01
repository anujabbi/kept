// Material 3's `AlertDialog` and `TextButton` as the Settings screens use them. They are
// Android's own components, so there is no Kotlin file behind this one: the measures are
// Material's, read off the reference phone (`docs/ios/phase0/shots/settings_dialog_*.png`).

import KeptUI
import SwiftUI

private typealias D = DaybreakColors

/// What a press looks like where Android draws a ripple: the content colour at 10% over the
/// control while the finger is down, as the KeptUI components show it.
struct PressTint<S: Shape>: ButtonStyle {
    let shape: S
    var color: Color = DaybreakColors.ink

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay { shape.fill(color.opacity(configuration.isPressed ? 0.1 : 0)).allowsHitTesting(false) }
            .contentShape(Rectangle())
    }
}

/// A dialog: the page dimmed to 60% black, and over it a cream card (280 to 320pt wide, radius 28,
/// 24pt padding) with the `title` (18/700), the `text` 16pt under it, and the buttons 24pt under
/// that, at the trailing edge, 8pt apart. A tap on the dimmed page is `onDismissRequest`.
///
/// It fills the space it is given; `keptDialog(isPresented:content:)` gives it the whole screen.
struct KeptAlertDialog<Content: View, Buttons: View>: View {
    private let onDismissRequest: () -> Void
    private let title: String
    private let text: Content
    private let buttons: Buttons

    /// `buttons` are the dismiss button, then the confirm button, as Material orders them.
    init(onDismissRequest: @escaping () -> Void, title: String, @ViewBuilder text: () -> Content, @ViewBuilder buttons: () -> Buttons) {
        self.onDismissRequest = onDismissRequest
        self.title = title
        self.text = text()
        self.buttons = buttons()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .circular)
        ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onDismissRequest)
                .accessibilityHidden(true)
            DialogWidth {
                VStack(alignment: .leading, spacing: 0) {
                    KeptText(title, style: DaybreakType.section, color: D.ink)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.bottom, 16)
                    text.padding(.bottom, 24)
                    SettingsFlowRow(arrangement: .end, spacing: 8, lineSpacing: 12) { buttons }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(D.cream, in: shape)
                .clipShape(shape)
            }
            .padding(.horizontal, 16)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityAction(.escape, onDismissRequest)
    }
}

/// Sizes a dialog card as Android does: as wide as its content wants on one line, but no less
/// than Material's 280pt and no more than the 320pt an Android dialog window gives it (or the
/// room there is); then as tall as the content is at that width.
private struct DialogWidth: Layout {
    private func width(_ proposal: ProposedViewSize, _ subviews: Subviews) -> CGFloat {
        let wanted = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let room = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 320
        return min(max(wanted, 280), 320, room)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = width(proposal, subviews)
        let height = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            subview.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
        }
    }
}

/// A dialog's text button: 48pt to touch, 12pt sides, 17/700 in `color`. Disabled, it shows
/// `color` as given (the caller picks the faint one) and takes no tap.
struct DialogButton: View {
    let text: String
    var color: Color = DaybreakColors.muted
    var enabled = true
    var tag: String?
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            KeptText(text, style: DaybreakType.button, color: color, textAlign: .center)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(minWidth: 58, minHeight: 48)
        }
        .buttonStyle(PressTint(shape: Capsule(style: .circular), color: color))
        .disabled(!enabled)
        .accessibilityIdentifier(tag ?? "")
    }
}

extension View {
    /// Shows `content` over the whole screen while `isPresented` is true, the tab bar included, as
    /// an Android dialog covers its window. The content dims the page itself (`KeptAlertDialog`).
    ///
    /// On a Mac, where only tests and previews run, nothing is shown: they draw the dialog directly.
    @ViewBuilder
    func keptDialog(isPresented: Bool, @ViewBuilder content: @escaping () -> some View) -> some View {
        #if os(iOS)
        background { DialogHost(isPresented: isPresented, content: content) }
        #else
        self
        #endif
    }
}

#if os(iOS)
/// Presents the dialog as a see-through cover, so it lies over everything on screen. The cover
/// arrives with no slide; the dialog fades in over 150ms, or at once with reduce motion.
private struct DialogHost<Content: View>: View {
    let isPresented: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .fullScreenCover(isPresented: .constant(isPresented)) {
                Faded { content() }
                    .presentationBackground(.clear)
            }
            // Only this helper's own presentation is unanimated; the page's animations are untouched.
            .transaction { $0.disablesAnimations = true }
    }
}

private struct Faded<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @State private var shown = false
    @Environment(\.localReduceMotion) private var reduceMotion

    var body: some View {
        content()
            .opacity(shown ? 1 : 0)
            .onAppear {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { shown = true }
            }
    }
}
#endif
