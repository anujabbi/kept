// Port of feature/gallery/GalleryScreen.kt.

import KeptCore
import KeptData
import KeptUI
import SwiftUI

public struct GalleryUi: Equatable, Sendable {
    public var cards: [GalleryCard]
    public var state: SprigState

    public init(cards: [GalleryCard] = [], state: SprigState = SprigState()) {
        self.cards = cards
        self.state = state
    }
}

@MainActor @Observable
public final class GalleryViewModel {
    public private(set) var state = GalleryUi()

    @ObservationIgnored private let deps: Dependencies

    public init(deps: Dependencies) {
        self.deps = deps
    }

    /// Follows the gallery and Sprig's state until cancelled.
    public func run() async {
        for await (g, s) in combineLatest(deps.sprig.gallery(), deps.sprig.state()) {
            state = GalleryUi(cards: g, state: s)
        }
    }
}

/// What sharing a reached form shows: the streak and date it was first reached, from its earliest
/// gallery entry. A form with no entry uses today's streak while it is the `current` form, else
/// its threshold. Sprig itself is where every streak starts: while current it shares "Day {n}
/// with Sprig" with today's streak; once passed, "Where it all started" and its tagline, never
/// "Day 0" (QA on PR #145).
public struct FormShare: Equatable, Sendable {
    public var form: SprigForm
    public var streak: Int
    public var date: LocalDate?
    public var current: Bool

    public init(form: SprigForm, streak: Int, date: LocalDate?, current: Bool = false) {
        self.form = form
        self.streak = streak
        self.date = date
        self.current = current
    }

    /// The sheet's line under the name.
    public var sheetLine: String {
        form == .sprig ? "Where everyone starts" : "Reached at a \(streak)-day streak"
    }

    private var sprigPassed: Bool { form == .sprig && !current }

    public func content() -> ShareCard.Content {
        let subline: String = if sprigPassed {
            form.tagline
        } else if let date {
            // `d MMMM yyyy`, in English like the rest of the copy.
            "Reached \(date.day) \(Self.months[date.month - 1]) \(date.year)"
        } else {
            sheetLine
        }
        return ShareCard.Content(
            spec: SprigSpec(form: form, pose: .cheer),
            headline: sprigPassed ? Self.sprigPassedHeadline : ShareCard.formHeadline(form: form, streak: streak),
            subline: subline
        )
    }

    public static let sprigPassedHeadline = "Where it all started"

    private static let months = [
        "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December",
    ]

    public static func of(form: SprigForm, cards: [GalleryCard], state: SprigState) -> FormShare {
        let card = cards.filter { $0.form == form }.min { $0.unlockedDate < $1.unlockedDate }
        let current = form == state.form
        if let card { return FormShare(form: form, streak: card.streakAtUnlock, date: card.unlockedDate, current: current) }
        if current { return FormShare(form: form, streak: state.streakDays, date: nil, current: true) }
        return FormShare(form: form, streak: form.streakThreshold, date: nil)
    }
}

public struct GalleryScreen: View {
    private let deps: Dependencies
    @State private var vm: GalleryViewModel
    @State private var selectedId: Int?
    /// The card on its way to the system share sheet, once the form's sheet has closed.
    @State private var shared: ShareCard.Item?

    public init(deps: Dependencies) {
        self.deps = deps
        _vm = State(initialValue: GalleryViewModel(deps: deps))
    }

    /// The one sheet on show: a form's, or the system share sheet that takes its place.
    private enum Presented: Identifiable {
        case form(Int)
        case share(ShareCard.Item)

        var id: String {
            switch self {
            case .form(let id): "form \(id)"
            case .share(let item): "share \(item.file.path)"
            }
        }
    }

    private var presented: Binding<Presented?> {
        Binding(
            get: { shared.map(Presented.share) ?? selectedId.map(Presented.form) },
            set: { new in
                if new == nil {
                    selectedId = nil
                    shared = nil
                }
            }
        )
    }

    public var body: some View {
        let s = vm.state
        GalleryContent(s: s, onOpenForm: { selectedId = $0.id })
            .task { await vm.run() }
            .sheet(item: presented) { sheet in
                switch sheet {
                case .form(let id):
                    let share = FormShare.of(form: SprigForm.fromId(id), cards: s.cards, state: s.state)
                    FormSheet(share: share, onShare: {
                        // Android opens the chooser over the sheet and closes the sheet under it.
                        // Here the share sheet takes the form sheet's place.
                        shared = deps.shareCard(share.content())
                        selectedId = nil
                    })
                case .share(let item):
                    #if canImport(UIKit)
                    ShareSheet(item: item)
                    #else
                    let _ = item
                    EmptyView()
                    #endif
                }
            }
    }
}

private typealias D = DaybreakColors

/// Every word the Sprig tab shows above the grid, named by the tag of the text that shows it.
struct CollectionWords: Equatable, Sendable {
    var headline: String
    var day: String
    var pill: String
    var count: String
}

/// One card of the grid as it is drawn and read out. `onClick` is nil for a locked form: it has
/// no click at all, so VoiceOver does not offer one either.
struct FormCardModel {
    var tile: FormTile
    var tag: String
    var name: String
    var note: String
    var description: String
    var onClick: (() -> Void)?
}

/// The numbers one layout of the Sprig tab came out with, in points from the top left of the page.
/// Tests read them where the Android tests read the bounds of tagged nodes.
struct CollectionMetrics: Equatable, Sendable {
    var width = 0.0
    var inset = 0.0
    /// The hero column: where it starts, how wide it is, and how tall its three texts came out.
    var textLeft = 0.0
    var textTop = 0.0
    var textWidth = 0.0
    var textHeight = 0.0
    var crest = 0.0
    var sprigLeft = 0.0
    var sprigTop = 0.0
    var sprigSize = 0.0
    var skyHeight = 0.0
    var headlineStyle = DaybreakType.headline
    var pillStyle = DaybreakType.caption

    var sprigBottom: Double { sprigTop + sprigSize }
    var sprigRight: Double { sprigLeft + sprigSize }
    var textBottom: Double { textTop + textHeight }
}

@MainActor
final class CollectionMetricsRecorder {
    var last: CollectionMetrics?
}

extension EnvironmentValues {
    /// Set by tests to learn how the Sprig tab laid itself out.
    @Entry var collectionMetrics: CollectionMetricsRecorder? = nil
}

/// The Sprig tab in Daybreak (`A6-Collection`, spec Collection), without the view model so render
/// tests can draw it: a Tide sky with the current form, the streak, the pill toward the next form
/// and Sprig waving in its outfit; then "Forms" and a 3-column grid of all seven. The whole page
/// scrolls; the tab bar is outside it. Tapping a reached form calls `onOpenForm`; locked forms
/// have no click at all.
public struct GalleryContent: View {
    private let s: GalleryUi
    private let onOpenForm: (SprigForm) -> Void

    @Environment(\.windowInsets) private var insets
    @Environment(\.displayScale) private var displayScale
    @Environment(\.keptFontScale) private var fontScale
    @Environment(\.collectionMetrics) private var recorder

    public init(s: GalleryUi, onOpenForm: @escaping (SprigForm) -> Void) {
        self.s = s
        self.onOpenForm = onOpenForm
    }

    private var form: SprigForm { s.state.form }
    private var streak: Int { s.state.streakDays }
    private var galleryForms: [SprigForm] { s.cards.map(\.form) }

    var tiles: [FormTile] { CollectionForms.tiles(gallery: galleryForms, current: form) }

    var words: CollectionWords {
        CollectionWords(
            headline: form.displayName,
            day: CollectionCopy.day(streak),
            pill: CollectionCopy.nextPill(streak),
            count: CollectionCopy.reached(CollectionForms.reachedCount(gallery: galleryForms, current: form))
        )
    }

    var cards: [FormCardModel] {
        let onOpenForm = onOpenForm
        return tiles.map { tile in
            FormCardModel(
                tile: tile,
                tag: "collection_form_\(tile.form.kotlinName)",
                name: tile.form.displayName,
                note: CollectionCopy.note(tile),
                description: CollectionCopy.description(tile),
                onClick: tile.tappable ? { onOpenForm(tile.form) } : nil
            )
        }
    }

    private enum Part: Hashable, Sendable {
        case headline, day, pill
    }

    public var body: some View {
        let inset = insets.statusBars
        let form = form
        let words = words
        let cards = cards
        GeometryReader { geometry in
            let maxWidth = Double(geometry.size.width)
            let screen = Int(maxWidth)
            let widths = CollectionSprig.widths(screen)
            let textWidth = Double(widths.textDp)
            let headlineStyle = Hero.headlineStyle(words.headline, width: textWidth, fontScale: fontScale)
            let pillStyle = Hero.pillStyle(words.pill, width: textWidth, fontScale: fontScale)
            MeasuringHeights {
                KeptText(words.headline, style: headlineStyle).frame(width: textWidth, alignment: .leading).measuredHeight(Part.headline)
                KeptText(words.day, style: Hero.dayStyle).frame(width: textWidth, alignment: .leading).measuredHeight(Part.day)
                KeptText(words.pill, style: pillStyle, softWrap: false, maxLines: 1).measuredHeight(Part.pill)
            } content: { (heights: [Part: Double]) in
                let grid = PixelGrid(displayScale)
                // The headline block's height, measured; a taller block (large font) moves the hill down.
                let pillPx = max(grid.px(Hero.pillMin), grid.textPx(height: heights[.pill] ?? 0, style: pillStyle, fontScale: fontScale))
                let textPx = grid.textPx(height: heights[.headline] ?? 0, style: headlineStyle, fontScale: fontScale)
                    + grid.px(Hero.dayGap) + grid.textPx(height: heights[.day] ?? 0, style: Hero.dayStyle, fontScale: fontScale)
                    + grid.px(Hero.pillGap) + pillPx
                let textBottom = CollectionSprig.textTopDp + grid.dp(textPx)
                let crest = CollectionSprig.crestDp(textBottom)
                let skyHeight = inset + Double(crest) + Hill.rise
                let sprig = Double(widths.sprigDp)
                let sprigTop = inset + Double(CollectionSprig.sprigTopDp(crestDp: crest, sprigDp: widths.sprigDp, screenDp: screen))
                let sprigLeft = maxWidth - Double(CollectionSprig.sprigEndDp) - sprig
                let _ = record(CollectionMetrics(
                    width: maxWidth, inset: inset, textLeft: Double(CollectionSprig.textSideDp), textTop: inset + Double(CollectionSprig.textTopDp),
                    textWidth: textWidth,
                    textHeight: (heights[.headline] ?? 0) + Hero.dayGap + (heights[.day] ?? 0) + Hero.pillGap + max(Hero.pillMin, heights[.pill] ?? 0),
                    crest: inset + Double(crest), sprigLeft: sprigLeft, sprigTop: sprigTop, sprigSize: sprig, skyHeight: skyHeight,
                    headlineStyle: headlineStyle, pillStyle: pillStyle
                ))
                KeptScroll {
                    VStack(alignment: .leading, spacing: 0) {
                        SkyScaffold(
                            sky: Sky.tide,
                            skyHeight: skyHeight,
                            skyContent: {
                                // Where the hill's crest is, for tests; draws nothing. One point, not none: a UI test
                                // cannot read where an element of no size is.
                                Color.clear.frame(width: 1, height: 1).offset(y: inset + Double(crest)).accessibilityIdentifier("collection_crest")
                                SprigView(form: form, pose: .wave, wilted: s.state.wilted)
                                    .frame(width: sprig, height: sprig)
                                    .offset(x: sprigLeft, y: sprigTop)
                                    .accessibilityIdentifier("collection_sprig")
                                Hero(words: words, headlineStyle: headlineStyle, pillStyle: pillStyle, width: textWidth)
                                    .padding(.top, inset + Double(CollectionSprig.textTopDp))
                                    .padding(.leading, Double(CollectionSprig.textSideDp))
                            }
                        )
                        .frame(height: skyHeight)
                        // `A6`: the row starts 8pt under the sky's bottom edge (300), which is 48 below the
                        // crest; the scaffold's sky ends 52 below it, so 4pt are left here.
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            KeptText(CollectionCopy.forms, style: DaybreakType.section, color: D.ink)
                            Spacer(minLength: 0)
                            KeptText(words.count, style: DaybreakType.bodySmall, color: D.muted, fontWeight: .semiBold, textAlign: .end, maxLines: 1)
                                .accessibilityIdentifier("collection_count")
                        }
                        .padding(EdgeInsets(top: grid.snapped(4), leading: 24, bottom: grid.snapped(10), trailing: 24))
                        FormsGrid(cards: cards, screenDp: screen)
                    }
                    .containerIdentifier("collection_page")
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
        }
        .background(D.cream)
        .containerIdentifier("collection_screen")
    }

    private func record(_ metrics: CollectionMetrics) {
        recorder?.last = metrics
    }
}

extension SprigForm {
    /// The form's name in the Android source (`SprigForm.BLOOM.name`), which its test tags are built from.
    fileprivate var kotlinName: String { String(describing: self).uppercased() }
}

/// "{Form}" (44/800, never split inside a word), "Day {n} of your streak" and the pill.
private struct Hero: View {
    let words: CollectionWords
    let headlineStyle: KeptTextStyle
    let pillStyle: KeptTextStyle
    let width: Double

    static let dayStyle = DaybreakType.body.copy(fontSize: 16, lineHeight: 16 * 1.35, fontWeight: .semiBold)
    static let dayGap = 8.0
    static let pillGap = 14.0
    static let pillMin = 30.0

    static func headlineStyle(_ name: String, width: Double, fontScale: Double) -> KeptTextStyle {
        let base = DaybreakType.headline.copy(fontSize: 44, lineHeight: 44, letterSpacing: .em(-0.02))
        return fitLongestWord(text: name, style: base, width: width, fontScale: fontScale)
    }

    /// The pill's words are joined by no-break spaces, so it shrinks rather than wraps. Fitted
    /// 1pt inside its padding: the padding's pixel rounding can leave the text 1px less room.
    static func pillStyle(_ pill: String, width: Double, fontScale: Double) -> KeptTextStyle {
        fitLongestWord(text: pill, style: DaybreakType.caption.copy(lineHeight: 16, fontWeight: .bold), width: width - 25, fontScale: fontScale)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            KeptText(words.headline, style: headlineStyle, color: D.ink).accessibilityIdentifier("collection_headline")
            KeptText(words.day, style: Self.dayStyle, color: D.tideInk)
                .padding(.top, Self.dayGap)
                .accessibilityIdentifier("collection_day")
            KeptText(words.pill, style: pillStyle, color: D.tidePill, softWrap: false, maxLines: 1)
                .accessibilityIdentifier("collection_pill")
                .padding(.horizontal, 12)
                .frame(minHeight: Self.pillMin)
                .background(D.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 15, style: .circular))
                .padding(.top, Self.pillGap)
        }
        .frame(width: width, alignment: .leading)
    }
}

private let tileGap = 10.0
private let gridSide = 20.0
private let tilePadX = 6.0
private let tileBorder = 2.0
private let tileRadius = 22.0

/// Three columns, 10pt apart, 20pt sides; every card in a row as tall as the tallest.
private struct FormsGrid: View {
    let cards: [FormCardModel]
    let screenDp: Int
    @Environment(\.keptFontScale) private var fontScale
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let grid = PixelGrid(displayScale)
        let tile = (Double(screenDp) - gridSide * 2 - tileGap * 2) / 3
        let inner = tile - tilePadX * 2 - tileBorder * 2
        // One size for every card: the longest name (and note) fits whole, so the cards match.
        let nameStyle = fitLongestWord(
            text: cards.map(\.name).joined(separator: " "),
            style: DaybreakType.rowTitle.copy(fontSize: 15, lineHeight: 20, fontWeight: .extraBold),
            width: inner, fontScale: fontScale
        )
        let noteStyle = fitLongestWord(
            text: cards.map(\.note).joined(separator: " "),
            style: DaybreakType.smallLabel.copy(fontWeight: .semiBold),
            width: inner, fontScale: fontScale
        )
        let rows = stride(from: 0, to: cards.count, by: 3).map { Array(cards[$0..<min($0 + 3, cards.count)]) }
        VStack(alignment: .leading, spacing: grid.snapped(tileGap)) {
            ForEach(rows.indices, id: \.self) { index in
                let row = rows[index]
                HStack(alignment: .top, spacing: grid.snapped(tileGap)) {
                    ForEach(row.indices, id: \.self) { column in
                        FormCard(card: row[column], nameStyle: nameStyle, noteStyle: noteStyle)
                    }
                    ForEach(0..<(3 - row.count), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity).frame(height: 0)
                    }
                }
                // Every card as tall as the tallest in its row.
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(EdgeInsets(top: 0, leading: grid.snapped(gridSide), bottom: 28, trailing: grid.snapped(gridSide)))
        .containerIdentifier("collection_grid")
    }
}

/// `brightness(0) opacity(0.16)` in `A6`.
private let lockedAlpha = 0.16
private let dash = 6.0
private let dashGap = 4.0
private let shareLabel = "Share"

/// One form (`A6` card): reached is a white card in full colour, current a purple-tint card with a
/// purple ring and "You are here", locked a dashed outline with the silhouette and "Day {n}".
private struct FormCard: View {
    let card: FormCardModel
    let nameStyle: KeptTextStyle
    let noteStyle: KeptTextStyle
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: tileRadius, style: .circular)
        let status = card.tile.status
        let (bg, stroke, ink): (Color, Color, Color) = switch status {
        case .current: (D.purpleTint, D.purple, D.purple)
        case .reached: (D.white, D.rowLine, D.ink)
        case .locked: (.clear, D.ring, D.muted)
        }
        let grid = PixelGrid(displayScale)
        let face = VStack(alignment: .center, spacing: grid.snapped(2)) {
            SprigView(form: card.tile.form, pose: .idle, silhouetteAlpha: status == .locked ? lockedAlpha : nil, animate: false)
                .frame(width: 72, height: 72)
            KeptText(card.name, style: nameStyle, color: ink, textAlign: .center)
            KeptText(card.note, style: noteStyle, color: D.muted, textAlign: .center)
        }
        .padding(EdgeInsets(top: grid.snapped(10), leading: tilePadX, bottom: grid.snapped(12), trailing: tilePadX))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(bg, in: shape)
        .overlay {
            if status == .locked {
                DashedOutline().stroke(stroke, style: StrokeStyle(lineWidth: tileBorder, dash: [dash, dashGap])).allowsHitTesting(false)
            } else {
                shape.strokeBorder(stroke, lineWidth: tileBorder).allowsHitTesting(false)
            }
        }
        .contentShape(shape)
        if let onClick = card.onClick {
            Button(action: onClick) { face }
                .buttonStyle(CardPress(shape: shape))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(card.description)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(shareLabel)
                .accessibilityAction { onClick() }
                .accessibilityIdentifier(card.tag)
        } else {
            // Locked cards get a label and nothing else.
            face
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(card.description)
                .accessibilityIdentifier(card.tag)
        }
    }
}

/// A locked card's outline: the card's edge half a line in, so the stroke stays inside it. It
/// starts where Android's rounded rectangle does, above the bottom left corner going up, so the
/// dashes fall in the same places.
private struct DashedOutline: Shape {
    func path(in rect: CGRect) -> Path {
        let box = rect.insetBy(dx: tileBorder / 2, dy: tileBorder / 2)
        let r = min(tileRadius - tileBorder / 2, box.width / 2, box.height / 2)
        var path = Path()
        path.move(to: CGPoint(x: box.minX, y: box.maxY - r))
        path.addLine(to: CGPoint(x: box.minX, y: box.minY + r))
        path.addArc(center: CGPoint(x: box.minX + r, y: box.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        path.addLine(to: CGPoint(x: box.maxX - r, y: box.minY))
        path.addArc(center: CGPoint(x: box.maxX - r, y: box.minY + r), radius: r, startAngle: .degrees(270), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: box.maxX, y: box.maxY - r))
        path.addArc(center: CGPoint(x: box.maxX - r, y: box.maxY - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        path.addLine(to: CGPoint(x: box.minX + r, y: box.maxY))
        path.addArc(center: CGPoint(x: box.minX + r, y: box.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        path.closeSubpath()
        return path
    }
}

/// What a press looks like where Android draws a ripple: ink at 10% over the card while the finger is down.
private struct CardPress<S: Shape>: ButtonStyle {
    let shape: S

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.overlay { shape.fill(D.ink.opacity(configuration.isPressed ? 0.1 : 0)).allowsHitTesting(false) }
    }
}

/// The share flow for a reached form: the form, when it was reached, and "Share this form", in a
/// sheet as tall as its content. On Android this is the `ShareSheet` composable; here that name
/// is the system share sheet's (`Shared/ShareSheet.swift`).
private struct FormSheet: View {
    let share: FormShare
    let onShare: () -> Void
    /// Roughly the content's height, until it has been measured.
    @State private var height = 430.0

    var body: some View {
        FormSheetContent(share: share, onShare: onShare)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: Double.self) { Double($0.size.height) } action: { height = $0 }
            .frame(maxHeight: .infinity, alignment: .top)
            .presentationDetents([.height(height)])
            // The handle is drawn with the content, where Android has it.
            .presentationDragIndicator(.hidden)
            .presentationCornerRadius(26)
            .presentationBackground(D.cream)
    }
}

/// What the form's sheet holds, without the sheet, so render tests can draw it.
struct FormSheetContent: View {
    let share: FormShare
    let onShare: () -> Void

    var body: some View {
        VStack(alignment: .center, spacing: 0) {
            // The sheet's drag handle: 32 × 4 with 22pt above and below.
            Capsule(style: .circular).fill(D.muted).frame(width: 32, height: 4).padding(.vertical, 22).accessibilityHidden(true)
            VStack(alignment: .center, spacing: 0) {
                SprigView(form: share.form, pose: .cheer).frame(width: 180, height: 180)
                KeptText(share.form.displayName, style: DaybreakType.pageTitle, color: D.ink)
                KeptText(share.sheetLine.unbrokenAtHyphens, style: DaybreakType.body, color: D.muted, textAlign: .center).padding(.top, 4)
                Color.clear.frame(height: 6)
                KeptText(share.form.tagline, style: DaybreakType.bodySmall, color: D.muted, textAlign: .center)
                Color.clear.frame(height: 18)
                PrimaryButton(text: "Share this form", onClick: onShare).accessibilityIdentifier("collection_share")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
            .containerIdentifier("collection_share_sheet")
        }
        .frame(maxWidth: .infinity)
    }
}
