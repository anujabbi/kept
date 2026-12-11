// Port of feature/restore/RestoreScreen.kt.

import KeptCore
import KeptUI
import SwiftUI

/// "Welcome back." (#319): shown before anything else when a backup brought KEPT's data back. A
/// dawn sky like the welcome with Sprig behind the hill, what came back, and a fixed footer with
/// **Start fresh** (primary) and **Restore what I had**. Leaving the app asks again next time, as
/// nothing was chosen.
public struct RestoreScreen: View {
    private let onChosen: (StartScreen) -> Void
    @State private var vm: RestoreViewModel

    public init(deps: Dependencies, onChosen: @escaping (StartScreen) -> Void) {
        self.onChosen = onChosen
        _vm = State(initialValue: RestoreViewModel(deps: deps))
    }

    public var body: some View {
        RestoreContent(found: vm.found, onStartFresh: { vm.startFresh() }, onRestore: { vm.restore() })
            .task { await vm.load() }
            .onChange(of: vm.chosen) { _, chosen in
                if let chosen { onChosen(chosen) }
            }
    }
}

/// The page without the view model, so render tests can draw it.
struct RestoreContent: View {
    let found: RestoreFound?
    let onStartFresh: () -> Void
    let onRestore: () -> Void

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                KeptScroll {
                    VStack(alignment: .leading, spacing: 0) {
                        RestoreSky(width: Double(geometry.size.width))
                        VStack(alignment: .leading, spacing: 0) {
                            if let found { RestoreFoundGroup(found: found) }
                        }
                        .padding(EdgeInsets(top: 4, leading: 20, bottom: 16, trailing: 20))
                    }
                }
                // The page moves only when it is taller than the screen, as on Android.
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                RestoreFooter(onStartFresh: onStartFresh, onRestore: onRestore)
            }
        }
        .background(D.cream)
        .containerIdentifier("restore")
        .testBounds("restore")
    }
}

private let D = DaybreakColors.self

private let restoreLabelStyle = DaybreakType.rowTitle.copy(fontSize: 15, fontWeight: .extraBold, letterSpacing: .em(0.04))
private let restoreLineStyle = DaybreakType.body.copy(fontSize: 18, lineHeight: 18 * 1.35)
private let restoreSmallStyle = DaybreakType.bodySmall.copy(lineHeight: 14 * 1.3)
private let restoreFoundTitleStyle = DaybreakType.rowTitle.copy(fontSize: 17, lineHeight: 17 * 1.2)

/// The headline (46/46), stepped down until no word of it is split.
func restoreHeadlineStyle(width: Double, fontScale: Double) -> KeptTextStyle {
    fitLongestWord(text: RestoreCopy.headline, style: DaybreakType.display.copy(fontSize: 46, lineHeight: 46), width: width, fontScale: fontScale)
}

/// Where the dawn band's parts go, in points from the top of the screen, from the height of its
/// words. Android measures the words in whole pixels and sizes the sky from them; the same sums
/// are done here on this screen's pixel grid (`PixelGrid`).
struct RestoreSkyLayout: Equatable {
    static let textTop = 40.0
    static let textSide = 28.0
    static let textGap = 12.0
    /// The line keeps clear of the right edge by this much more than the headline.
    static let bodyEnd = 12.0
    static let sprigGap = 18.0
    static let sprig = 150.0
    /// The hill's crest cuts Sprig about two thirds of the way down, as on the welcome.
    static let sprigAboveCrest = 0.62

    var textWidth: Double
    var headlineStyle: KeptTextStyle
    /// The label, headline and line with the gaps between them.
    var textHeight: Double
    var sprigTop: Double
    var skyHeight: Double

    init(screenWidth: Double, top: Double, grid: PixelGrid) {
        textWidth = max(screenWidth - 2 * Self.textSide, 0)
        headlineStyle = restoreHeadlineStyle(width: textWidth, fontScale: grid.fontScale)
        let textPx = grid.heightPx(RestoreCopy.label, restoreLabelStyle, width: textWidth) + grid.px(Self.textGap)
            + grid.heightPx(RestoreCopy.headline, headlineStyle, width: textWidth) + grid.px(Self.textGap)
            + grid.heightPx(IPhoneCopy.restoreBody, restoreLineStyle, width: max(textWidth - Self.bodyEnd, 0))
        textHeight = grid.points(textPx)
        sprigTop = top + Self.textTop + textHeight + Self.sprigGap
        skyHeight = grid.snap(sprigTop + Self.sprig * Self.sprigAboveCrest + Hill.rise)
    }

    /// Sprig's box ends where the sky does, as Compose fits it into the sky's box: a little short
    /// of square, so the art is drawn that much smaller and its feet stop at the sky's bottom edge.
    var sprigHeight: Double { min(Self.sprig, skyHeight - sprigTop) }
}

/// The dawn band: "KEPT", the headline, the line, then Sprig rising behind the hill. `width` is
/// the screen's.
private struct RestoreSky: View {
    let width: Double
    @Environment(\.windowInsets) private var insets
    @Environment(\.keptFontScale) private var fontScale
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let layout = RestoreSkyLayout(screenWidth: width, top: insets.statusBars, grid: PixelGrid(scale: displayScale, fontScale: fontScale))
        SkyScaffold(
            sky: Sky.dawn,
            skyHeight: layout.skyHeight,
            skyContent: {
                SprigView(form: .bud, pose: .idle)
                    .frame(width: RestoreSkyLayout.sprig, height: layout.sprigHeight)
                    .testTag("restore_sprig")
                    .offset(x: (width - RestoreSkyLayout.sprig) / 2, y: layout.sprigTop)
                RestoreHeader(layout: layout)
                    .padding(EdgeInsets(top: insets.statusBars + RestoreSkyLayout.textTop, leading: RestoreSkyLayout.textSide, bottom: 0, trailing: RestoreSkyLayout.textSide))
            }
        )
        .frame(height: layout.skyHeight)
    }
}

private struct RestoreHeader: View {
    let layout: RestoreSkyLayout

    var body: some View {
        VStack(alignment: .leading, spacing: RestoreSkyLayout.textGap) {
            KeptText(RestoreCopy.label, style: restoreLabelStyle, color: D.ink)
            KeptText(RestoreCopy.headline, style: layout.headlineStyle, color: D.ink)
                .accessibilityAddTraits(.isHeader)
                .testTag("restore_headline")
            KeptText(IPhoneCopy.restoreBody, style: restoreLineStyle, color: D.ink)
                .padding(.trailing, RestoreSkyLayout.bodyEnd)
                .testTag("restore_body")
        }
        .frame(width: layout.textWidth, alignment: .leading)
    }
}

/// "We found": the habits by name, then the streak and any Sprigs.
private struct RestoreFoundGroup: View {
    let found: RestoreFound

    var body: some View {
        RowGroup(title: RestoreCopy.found) {
            RestoreFoundRow(
                icon: DaybreakIcons.Check,
                title: RestoreCopy.habits(found.habitNames.count),
                line: found.habitNames.isEmpty ? nil : found.habitNames.joined(separator: ", "),
                first: true
            )
            RestoreFoundRow(icon: DaybreakIcons.Flame, title: RestoreCopy.streak(found.streakDays), line: RestoreCopy.sprigs(found.sprigs), first: false)
        }
        .containerIdentifier("restore_found")
        .testBounds("restore_found")
    }
}

private struct RestoreFoundRow: View {
    let icon: ImageVector
    let title: String
    let line: String?
    let first: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            RoundedRectangle(cornerRadius: 14, style: .circular).fill(D.purpleTint).frame(width: 40, height: 40)
                .overlay { Icon(icon, tint: D.purple).frame(width: 20, height: 20) }
            VStack(alignment: .leading, spacing: 0) {
                KeptText(title, style: restoreFoundTitleStyle, color: D.ink)
                if let line { KeptText(line, style: restoreSmallStyle, color: D.muted) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .ruleAbove(!first)
        // One thing to hear: "2 habits, Exercise, Read".
        .accessibilityElement(children: .combine)
    }
}

/// Fixed under the scroll: Start fresh (ink), Restore what I had (outline), and what Start fresh costs.
private struct RestoreFooter: View {
    let onStartFresh: () -> Void
    let onRestore: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(D.line).frame(height: 1.5)
            VStack(alignment: .center, spacing: 10) {
                PrimaryButton(text: RestoreCopy.startFresh, onClick: onStartFresh).testTag("restore_start_fresh")
                SecondaryButton(text: RestoreCopy.restore, onClick: onRestore).testTag("restore_keep")
                KeptText(RestoreCopy.note, style: restoreSmallStyle, color: D.muted, textAlign: .center).testTag("restore_note")
            }
            .padding(EdgeInsets(top: 14, leading: 20, bottom: 16, trailing: 20))
            .frame(maxWidth: .infinity)
            .navigationBarsPadding()
        }
        .background(D.cream)
    }
}
