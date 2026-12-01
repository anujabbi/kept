// Port of core/ui/StepPage.kt.

import SwiftUI

// The onboarding page frame (`A10`–`A13`), shared with the Settings pages that reuse its
// bodies (`A12-Exceptions-settings`, `A13-Permissions-settings`): a header with a back arrow
// (and, in onboarding, the 6-segment progress bar), a page title and line, a scrolling body and
// a fixed footer over a 1.5pt rule.

private typealias D = DaybreakColors

/// What sits at the top of a page.
public enum PageHeader {
    /// Onboarding: back arrow and the progress bar at `step` of `total`.
    case progress(step: Int, total: Int, onBack: () -> Void)

    /// A Settings page: the back arrow alone.
    case back(onBack: () -> Void)

    public var onBack: () -> Void {
        switch self {
        case .progress(_, _, let onBack), .back(let onBack): onBack
        }
    }
}

/// The header row: padding `24 20 4 12`, a 44pt back arrow (48 to touch), then the bar.
public struct PageHeaderRow: View {
    private let header: PageHeader
    private let color: Color

    public init(header: PageHeader, color: Color = DaybreakColors.ink) {
        self.header = header
        self.color = color
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Button(action: header.onBack) {
                Icon(DaybreakIcons.Back, tint: color).frame(width: 22, height: 22)
                    .frame(width: 48, height: 48)
                    .contentShape(Circle())
            }
            .buttonStyle(PressedOverlay(shape: Circle(), color: color))
            .accessibilityLabel("Back")
            .accessibilityIdentifier("page_back")
            if case .progress(let step, let total, _) = header { StepProgress(step: step, total: total) }
        }
        .padding(EdgeInsets(top: 22, leading: 10, bottom: 2, trailing: 20))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One 6pt segment per step (six in onboarding), 6pt apart: purple up to `step`, `#E6DCCE` after.
public struct StepProgress: View {
    private let step: Int
    private let total: Int

    public init(step: Int, total: Int) {
        self.step = step
        self.total = total
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach(0..<max(total, 0), id: \.self) { i in
                RoundedRectangle(cornerRadius: 3, style: .circular).fill(i < step ? D.purple : D.field).frame(maxWidth: .infinity).frame(height: 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(step) of \(total)")
        .accessibilityIdentifier("step_progress")
    }
}

/// Title (34/800, never split inside a word) and its line (15/1.4, muted): padding `6 24 18`.
/// `width` is the page's width; the title has 24pt each side of it.
public struct PageTitle: View {
    private let title: String
    private let line: String?
    private let width: Double
    private let style: KeptTextStyle
    @Environment(\.keptFontScale) private var fontScale

    public init(title: String, line: String?, width: Double, style: KeptTextStyle = DaybreakType.pageTitle) {
        self.title = title
        self.line = line
        self.width = width
        self.style = style
    }

    public var body: some View {
        TitleBlock(title: title, line: line, width: width, style: style, fontScale: fontScale)
            .padding(EdgeInsets(top: 6, leading: 24, bottom: 18, trailing: 24))
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The title and its line, without the padding that differs between a pinned and a scrolling title.
private struct TitleBlock: View {
    let title: String
    let line: String?
    let width: Double
    let style: KeptTextStyle
    let fontScale: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            KeptText(title, style: fitLongestWord(text: title, style: style, width: width - 48, fontScale: fontScale), color: D.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("page_title")
            if let line {
                KeptText(line, style: DaybreakType.body, color: D.muted).padding(.top, 8)
            }
        }
    }
}

/// The fixed footer: a 1.5pt `#EFE4D6` rule on top, padding `12 20 28`, 8pt between its parts.
public struct StepFooter<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        VStack(alignment: .center, spacing: 8) { content }
            .padding(EdgeInsets(top: 12, leading: 20, bottom: 28, trailing: 20))
            .frame(maxWidth: .infinity)
            .navigationBarsPadding()
            // The rule is centred on the footer's top edge, half above it, as on Android.
            .background(alignment: .top) { Rectangle().fill(D.line).frame(height: 1.5).offset(y: -0.75) }
            .background(D.cream)
    }
}

/// A cream page: `header`, the title block, the `body` (a lazy list with 20pt sides) and an
/// optional fixed `footer`. The title stays put above the list as in the design; from font
/// scale 1.5 it scrolls with the list, so a small screen at a large font keeps room for the body.
/// `titleStyle` is 34/800 unless a page's design says otherwise (Your habits is 40).
///
/// The body's rows are stacked `bodySpacing` apart, each offered the list's full width.
public struct StepPage<Footer: View, PageBody: View>: View {
    private let header: PageHeader
    private let title: String
    private let line: String?
    private let footer: Footer?
    private let bodySpacing: Double
    private let titleStyle: KeptTextStyle
    private let pageBody: PageBody
    @Environment(\.keptFontScale) private var fontScale

    public init(
        header: PageHeader,
        title: String,
        line: String?,
        @ViewBuilder footer: () -> Footer,
        bodySpacing: Double = 8,
        titleStyle: KeptTextStyle = DaybreakType.pageTitle,
        @ViewBuilder body: () -> PageBody
    ) {
        self.header = header
        self.title = title
        self.line = line
        self.footer = footer()
        self.bodySpacing = bodySpacing
        self.titleStyle = titleStyle
        pageBody = body()
    }

    public var body: some View {
        let pinned = fontScale < 1.5
        GeometryReader { geometry in
            let width = geometry.size.width
            VStack(alignment: .leading, spacing: 0) {
                PageHeaderRow(header: header)
                if pinned { PageTitle(title: title, line: line, width: width, style: titleStyle) }
                KeptScroll {
                    LazyVStack(alignment: .leading, spacing: bodySpacing) {
                        if !pinned {
                            // The title block inside the list, which already has 20pt sides: 4pt more to reach the design's 24.
                            TitleBlock(title: title, line: line, width: width, style: titleStyle, fontScale: fontScale)
                                .padding(EdgeInsets(top: 6, leading: 4, bottom: 10, trailing: 4))
                        }
                        pageBody
                    }
                    .padding(EdgeInsets(top: 0, leading: 20, bottom: 16, trailing: 20))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityIdentifier("page_body")
                if let footer {
                    StepFooter { footer }
                } else {
                    Color.clear.frame(height: 0).navigationBarsPadding()
                }
            }
            .statusBarsPadding()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(D.cream)
        }
    }
}

extension StepPage where Footer == EmptyView {
    /// A page with no footer.
    public init(
        header: PageHeader,
        title: String,
        line: String?,
        bodySpacing: Double = 8,
        titleStyle: KeptTextStyle = DaybreakType.pageTitle,
        @ViewBuilder body: () -> PageBody
    ) {
        self.header = header
        self.title = title
        self.line = line
        footer = nil
        self.bodySpacing = bodySpacing
        self.titleStyle = titleStyle
        pageBody = body()
    }
}
