// Port of feature/celebration/SprigEvolvesScreen.kt.

import KeptCore
import KeptData
import KeptUI
import Observation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The form reached, shown once when Home finds an unseen unlock (as before issue #130). The
/// gallery entry is marked seen as the screen opens; whether the pop, ring and petals have played
/// is kept here for as long as the screen is up, where Android keeps it in a `SavedStateHandle`
/// to survive a rotation.
@MainActor @Observable
public final class RevealViewModel {
    public private(set) var card: GalleryCard?

    private var introPlayed = false
    private let deps: Dependencies
    private let id: Int

    /// `galleryId` is the gallery entry to show, which Android reads from the route's arguments.
    public init(deps: Dependencies, galleryId: Int) {
        self.deps = deps
        id = galleryId
    }

    /// Follows the gallery until cancelled; the screen calls it from `.task`.
    public func run() async {
        for await list in deps.sprig.gallery() {
            card = list.first { $0.id == id }
        }
    }

    public func seen() {
        Task { try? await deps.sprig.markSeen(id) }
    }

    public var introPending: Bool { !introPlayed }

    public func introStarted() {
        introPlayed = true
    }
}

public struct SprigEvolvesScreen: View {
    private let deps: Dependencies
    private let onClose: () -> Void

    @State private var vm: RevealViewModel
    @State private var shared: ShareCard.Item?

    public init(deps: Dependencies, galleryId: Int, onClose: @escaping () -> Void) {
        self.deps = deps
        self.onClose = onClose
        _vm = State(initialValue: RevealViewModel(deps: deps, galleryId: galleryId))
    }

    public var body: some View {
        Group {
            if let c = vm.card {
                SprigEvolvesContent(
                    form: c.form,
                    daysKept: c.streakAtUnlock,
                    onShare: { share(c) },
                    onCarryOn: onClose,
                    playIntro: vm.introPending,
                    onIntroStarted: { vm.introStarted() }
                )
            } else {
                Color.clear
            }
        }
        .task {
            vm.seen()
            await vm.run()
        }
        .evolveShareSheet($shared)
    }

    /// Renders the share card for this evolution and hands it to the share sheet.
    private func share(_ c: GalleryCard) {
        let content = ShareCard.Content(
            spec: SprigSpec(form: c.form, pose: .cheer), headline: EvolveCopy.headline(c.form), subline: EvolveCopy.kept(c.streakAtUnlock)
        )
        shared = try? ShareCard.share(content: content) { deps.analytics.capture(event: $0) }
    }
}

/// `rgba(255,194,61,0.8)`, the ring; `0.25`, the glow under Sprig.
private let ringGold = Sky.gold.opacity(0.8)
private let glowGold = Sky.gold.opacity(0.25)

/// "Sprig evolves" (`A17-Evolve`, spec Moments): a night sky, "{n} days kept", "Sprig is now
/// {Form}", Sprig cheering in the new outfit at 280pt with its pop and a gold ring, the outfit and
/// what comes next, and "Share" and "Carry on". Without the view model, so render tests can draw
/// it. Sprig shrinks on a short screen or at a large font (down to 110pt) before the page
/// scrolls.
struct SprigEvolvesContent: View {
    let form: SprigForm
    let daysKept: Int
    let onShare: () -> Void
    let onCarryOn: () -> Void
    var playIntro = true
    var onIntroStarted: () -> Void = {}
    var frozenAtMs: Int?

    @Environment(\.windowInsets) private var insets
    @Environment(\.keptFontScale) private var fontScale
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let headline = EvolveCopy.headline(form)
        MomentClockReader(playIntro: playIntro, onIntroStarted: onIntroStarted, frozenAtMs: frozenAtMs) { clock in
            GeometryReader { geometry in
                page(clock: clock, headline: headline, width: whole(geometry.size.width), height: whole(geometry.size.height))
            }
            .background(Sky.night)
            .statusBarIcons(light: true)
            .accessibilityElement(children: .contain)
            .testTag("evolve")
            // VoiceOver hears the headline when the screen opens, as TalkBack hears the pane's title.
            .onAppear { AccessibilityNotification.Announcement(headline).post() }
        }
    }

    private func page(clock: MomentClock, headline: String, width: Int, height: Int) -> some View {
        let grid = PixelGrid(scale: displayScale, fontScale: fontScale)
        let top = whole(insets.statusBars)
        let bottom = whole(insets.navigationBars)
        let column = Double(width - 56)
        let kept = EvolveCopy.kept(daysKept)
        let line = EvolveCopy.line(form)
        let fitted = evolveHeadlineStyle(headline, width: column, fontScale: fontScale)
        let headPx = grid.heightPx(kept, keptStyle, width: column) + grid.px(6) + grid.heightPx(headline, fitted, width: column)
        let linePx = grid.heightPx(line, lineStyle, width: column)
        // Two buttons share the row, as tall as the taller of them: 56pt, or a wrapped label and its padding.
        let labelWidth = (column - 12) / 2 - 2 * buttonSide
        let labelPx = max(grid.heightPx(EvolveCopy.share, DaybreakType.button, width: labelWidth), grid.heightPx(EvolveCopy.carryOn, DaybreakType.button, width: labelWidth))
        let buttonsPx = max(grid.px(56), labelPx + 2 * grid.px(8))
        // Everything but Sprig: 72 above, the header, 30, 18, the line, at least 16, the buttons, 28.
        let rest = top + 72 + grid.ceilDp(headPx) + 30 + 18 + grid.ceilDp(linePx) + minGap + max(grid.ceilDp(buttonsPx), 56) + 28 + bottom
        let sprig = MomentFit.sprigDp(designDp: MomentFit.evolveDp, heightDp: height, restDp: rest, widthDp: width - 56)
        let total = max(height, rest + sprig)
        let gap = total - rest - sprig + minGap

        return ZStack(alignment: .top) {
            MomentPetals(clock: clock)
            KeptScroll {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        KeptText(kept, style: keptStyle, color: LockPalette.soft, textAlign: .center).testTag("evolve_kept")
                        Color.clear.frame(height: grid.snap(6))
                        KeptText(headline, style: fitted, color: DaybreakColors.skyTextLight, textAlign: .center)
                            .accessibilityAddTraits(.isHeader)
                            .testTag("evolve_headline")
                    }
                    // Each block of words takes the pixels Android gives it, so what follows starts where it does there.
                    .frame(maxWidth: .infinity)
                    .frame(height: grid.points(headPx), alignment: .top)
                    Color.clear.frame(height: grid.snap(30))
                    MomentSprig(form: form, sizeDp: sprig, designDp: MomentFit.evolveDp, ringDp: 220, ringColor: ringGold, clock: clock, glow: glowGold)
                    Color.clear.frame(height: grid.snap(18))
                    KeptText(line, style: lineStyle, color: LockPalette.soft, textAlign: .center)
                        .frame(maxWidth: .infinity)
                        .frame(height: grid.points(linePx), alignment: .top)
                        .testTag("evolve_line")
                    Color.clear.frame(height: grid.snap(Double(gap)))
                    HStack(alignment: .top, spacing: 12) {
                        EvolveButton(text: EvolveCopy.share, outlined: true, onClick: onShare).testTag("evolve_share")
                        EvolveButton(text: EvolveCopy.carryOn, outlined: false, onClick: onCarryOn).testTag("evolve_carry_on")
                    }
                    .frame(height: grid.points(buttonsPx))
                }
                // The bars' own heights here, not cut to whole points as they are in the sums above.
                .padding(EdgeInsets(top: grid.snap(insets.statusBars + 72), leading: 28, bottom: grid.snap(insets.navigationBars + 28), trailing: 28))
                .frame(maxWidth: .infinity)
                .frame(height: grid.snap(Double(total)), alignment: .top)
            }
            // The page moves only when it is taller than the screen, as on Android.
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
    }

    /// A length in whole points, cut off as Android's `toInt()` cuts a dp value.
    private func whole(_ points: Double) -> Int { Int((points + 0.001).rounded(.down)) }
}

/// One of the two buttons: fully round and as tall as its row, "Share" with a 2pt outline in the
/// sky's light text colour, "Carry on" filled gold with ink text.
private struct EvolveButton: View {
    let text: String
    let outlined: Bool
    let onClick: () -> Void

    var body: some View {
        let ink = outlined ? DaybreakColors.skyTextLight : DaybreakColors.ink
        let shape = Capsule(style: .circular)
        Button(action: onClick) {
            KeptText(text, style: DaybreakType.button, color: ink, textAlign: .center)
                .padding(.horizontal, buttonSide).padding(.vertical, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { if !outlined { shape.fill(Sky.gold) } }
                .overlay { if outlined { shape.strokeBorder(ink, lineWidth: 2) } }
                .contentShape(shape)
        }
        .buttonStyle(EvolvePress(color: ink))
    }
}

/// What a press looks like where Android draws a ripple: the label's colour at 10% over the button.
private struct EvolvePress: ButtonStyle {
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.overlay { Capsule(style: .circular).fill(color.opacity(configuration.isPressed ? 0.1 : 0)).allowsHitTesting(false) }
    }
}

/// The design's `margin-top: auto` above the buttons, at least this much.
private let minGap = 16

/// Two buttons share a 360pt screen; 10pt sides keep a large label on one line as long as possible.
private let buttonSide = 10.0

/// `font-size: 15px; font-weight: 700`.
private let keptStyle = DaybreakType.body.copy(fontWeight: .bold)

/// `font-size: 44px; line-height: 1; font-weight: 800; letter-spacing: -0.02em`.
private let headlineStyle = DaybreakType.headline.copy(fontSize: 44, lineHeight: 44)

/// The headline's style in a column `width` wide: smaller when its longest word would not fit.
func evolveHeadlineStyle(_ headline: String, width: Double, fontScale: Double) -> KeptTextStyle {
    fitLongestWord(text: headline, style: headlineStyle, width: width, fontScale: fontScale)
}

/// `font-size: 17px; line-height: 1.4; font-weight: 600`.
private let lineStyle = DaybreakType.body.copy(fontSize: 17, lineHeight: 17 * 1.4, fontWeight: .semiBold)

// MARK: - Sharing

extension View {
    /// Shows the system share sheet for `item` (the card's PNG and its text) while it is set, and
    /// clears it when the sheet closes. Nothing is shown on a Mac.
    fileprivate func evolveShareSheet(_ item: Binding<ShareCard.Item?>) -> some View {
        #if canImport(UIKit)
        sheet(isPresented: Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })) {
            if let shared = item.wrappedValue {
                ActivitySheet(items: [shared.file, shared.text]).ignoresSafeArea()
            }
        }
        #else
        self
        #endif
    }
}

#if canImport(UIKit)
/// `UIActivityViewController`, which has no SwiftUI form that takes a file and a text together.
private struct ActivitySheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif
