import CoreGraphics
import CoreText
import Foundation
import SwiftUI

// `KeptText` is the Android `Text(…)` composable: the text primitive every screen uses. It lays
// its lines out itself instead of using SwiftUI's `Text`, for two things `Text` cannot be made
// to do:
//
// - Break lines where Android does. Android fills each line with as many words as fit. SwiftUI
//   moves a word down to keep a single word from standing alone on the last line, so "What
//   habits will you / keep?" becomes "What habits will / you keep?", and no modifier turns that
//   off.
// - Put the lines a style's `lineHeight` apart on every iOS, also when that is tighter than the
//   font's own line (the display styles).

/// How a text's lines sit in its box, by the Android names.
public enum TextAlign: CaseIterable, Sendable {
    case start, center, end
}

/// What happens to text that does not fit `maxLines`: cut off, or ended with "…".
public enum TextOverflow: CaseIterable, Sendable {
    case clip, ellipsis
}

public enum TextDecoration: CaseIterable, Sendable {
    case lineThrough, underline
}

/// Text with parts in another weight or colour: what the Android `AnnotatedString` is used for.
/// A span takes the style and colour of the `KeptText` it is shown in, except what it sets.
public struct AnnotatedString: Equatable, Sendable {
    public struct Span: Equatable, Sendable {
        public var text: String
        public var fontWeight: FontWeight?
        public var color: Color?

        public init(_ text: String, fontWeight: FontWeight? = nil, color: Color? = nil) {
            self.text = text
            self.fontWeight = fontWeight
            self.color = color
        }
    }

    public var spans: [Span]

    public init(_ spans: [Span] = []) { self.spans = spans }

    public init(_ text: String) { spans = [Span(text)] }

    public var text: String { spans.map(\.text).joined() }

    public mutating func append(_ text: String, fontWeight: FontWeight? = nil, color: Color? = nil) {
        spans.append(Span(text, fontWeight: fontWeight, color: color))
    }
}

/// A piece of text in a `KeptTextStyle`, with the parameters of the Android `Text` composable:
/// `Text(title, style = s, color = c, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center,
/// maxLines = 2, overflow = TextOverflow.Ellipsis)` is
/// `KeptText(title, style: s, color: c, fontWeight: .bold, textAlign: .center, maxLines: 2, overflow: .ellipsis)`.
///
/// It is laid out as Android lays it out. Lines break only where Android breaks them (each line
/// takes every word that fits). The first baseline sits the font's ascent below the top,
/// baselines are `style.lineHeight` apart, and the box ends the font's descent below the last
/// baseline. A text on one line is as wide as its words; a wrapped text is as wide as the room
/// it was given.
///
/// The colour is a parameter, not the surrounding `foregroundStyle`, and it animates when it
/// changes inside an animation. VoiceOver reads the whole text as one element.
public struct KeptText: View {
    private let content: AnnotatedString
    private let style: KeptTextStyle
    private let color: Color
    private let textAlign: TextAlign
    private let textDecoration: TextDecoration?
    private let softWrap: Bool
    private let maxLines: Int?
    private let overflow: TextOverflow
    @Environment(\.keptFontScale) private var fontScale

    public init(
        _ text: AnnotatedString,
        style: KeptTextStyle,
        color: Color = .black,
        fontWeight: FontWeight? = nil,
        textDecoration: TextDecoration? = nil,
        textAlign: TextAlign = .start,
        softWrap: Bool = true,
        maxLines: Int? = nil,
        overflow: TextOverflow = .clip
    ) {
        content = text
        self.style = fontWeight.map { style.copy(fontWeight: $0) } ?? style
        self.color = color
        self.textAlign = textAlign
        self.textDecoration = textDecoration
        self.softWrap = softWrap
        self.maxLines = maxLines
        self.overflow = overflow
    }

    public init(
        _ text: String,
        style: KeptTextStyle,
        color: Color = .black,
        fontWeight: FontWeight? = nil,
        textDecoration: TextDecoration? = nil,
        textAlign: TextAlign = .start,
        softWrap: Bool = true,
        maxLines: Int? = nil,
        overflow: TextOverflow = .clip
    ) {
        self.init(AnnotatedString(text), style: style, color: color, fontWeight: fontWeight, textDecoration: textDecoration, textAlign: textAlign, softWrap: softWrap, maxLines: maxLines, overflow: overflow)
    }

    public var body: some View {
        let paragraph = TextParagraph(
            spans: content.spans, style: style, fontScale: fontScale, textAlign: textAlign, textDecoration: textDecoration,
            softWrap: softWrap, maxLines: maxLines, overflow: overflow
        )
        TextBox(paragraph: paragraph) {
            TextDrawing(paragraph: paragraph, color: color.resolve(in: EnvironmentValues()))
        }
        .accessibilityElement()
        .accessibilityLabel(content.text)
        .accessibilityAddTraits(.isStaticText)
    }
}

/// One text and everything that decides where its lines fall.
struct TextParagraph: Equatable, Sendable {
    var spans: [AnnotatedString.Span]
    var style: KeptTextStyle
    var fontScale: Double
    var textAlign: TextAlign
    var textDecoration: TextDecoration?
    var softWrap: Bool
    var maxLines: Int?
    var overflow: TextOverflow

    struct Line {
        let line: CTLine
        /// The left edge of the line's first glyph and its baseline, from the box's top left.
        let x: Double
        let baseline: Double
        let width: Double
    }

    struct Frame {
        var lines: [Line] = []
        var size = CGSize.zero
        var firstBaseline = 0.0
        var lastBaseline = 0.0
    }

    private var size: Double { style.scaledFontSize(fontScale: fontScale) }
    private var tracking: Double { style.tracking(fontScale: fontScale) }

    /// The text for CoreText. `color` paints every span that sets no colour of its own.
    private func attributed(color: CGColor) -> NSAttributedString {
        let out = NSMutableAttributedString()
        for span in spans {
            let font = (span.fontWeight.map { style.copy(fontWeight: $0) } ?? style).ctFont(fontScale: fontScale)
            let paint = span.color.map { $0.resolve(in: EnvironmentValues()).cgColor } ?? color
            var attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): paint,
            ]
            // Any kern value, even 0, switches the font's own pair kerning off in Core Text. Android
            // keeps pair kerning when a style has no letter spacing, so only set it when there is some.
            if tracking != 0 { attributes[NSAttributedString.Key(kCTKernAttributeName as String)] = tracking }
            out.append(NSAttributedString(string: span.text, attributes: attributes))
        }
        return out
    }

    /// The lines for a box `width` wide (nil: as wide as the text wants), as Android makes them.
    func frame(width: Double?, color: CGColor = CGColor(gray: 0, alpha: 1)) -> Frame {
        let text = attributed(color: color)
        let string = text.string as NSString
        let typesetter = CTTypesetterCreateWithAttributedString(text)
        let font = style.ctFont(fontScale: fontScale)
        let ascent = CTFontGetAscent(font)
        let descent = CTFontGetDescent(font) + CTFontGetLeading(font)
        let lineHeight = style.scaledLineHeight(fontScale: fontScale)
        let limit = max(1, maxLines ?? Int.max)
        // A stack asks what the text does with no width at all; there is nothing to break lines for.
        let wraps = softWrap && (width ?? 0) >= 1
        let wrapWidth = max(width ?? 0, 1)

        // Each line takes every word that fits; a line ends early only at a line feed.
        var ranges: [CFRange] = []
        var start = 0
        var truncated = false
        while start < string.length {
            if ranges.count == limit {
                truncated = true
                break
            }
            var count = wraps ? CTTypesetterSuggestLineBreak(typesetter, start, wrapWidth) : string.length - start
            let feed = string.range(of: "\n", range: NSRange(location: start, length: count)).location
            if feed != NSNotFound { count = feed - start + 1 }
            ranges.append(CFRange(location: start, length: max(count, 1)))
            start += max(count, 1)
        }
        if ranges.isEmpty || (!truncated && string.length > 0 && string.character(at: string.length - 1) == 0x0A && ranges.count < limit) {
            ranges.append(CFRange(location: string.length, length: 0))
        }

        var lines: [(line: CTLine, width: Double)] = ranges.map { range in
            let line = CTTypesetterCreateLine(typesetter, range)
            return (line, CTLineGetTypographicBounds(line, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(line))
        }
        // Too long for one unwrapped line, or more lines than allowed: the last line shown ends in "…".
        let cutShort = truncated || (!wraps && width != nil && (lines.last?.width ?? 0) > wrapWidth)
        if cutShort, overflow == .ellipsis, let width, let last = ranges.last {
            // The rest of the paragraph on one line, cut to the width.
            var end = string.range(of: "\n", range: NSRange(location: last.location, length: string.length - last.location)).location
            if end == NSNotFound { end = string.length }
            let rest = CTTypesetterCreateLine(typesetter, CFRange(location: last.location, length: end - last.location))
            let attributes = text.attributes(at: max(0, min(last.location, string.length - 1)), effectiveRange: nil)
            let token = CTLineCreateWithAttributedString(NSAttributedString(string: "\u{2026}", attributes: attributes))
            if let cut = CTLineCreateTruncatedLine(rest, max(width, 1), .end, token) {
                lines[lines.count - 1] = (cut, CTLineGetTypographicBounds(cut, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(cut))
            }
        }

        // One line is as wide as its words; wrapped or cut text takes the room it was given.
        let widest = lines.map(\.width).max() ?? 0
        let single = unwrappedWidth(typesetter, string)
        let boxWidth = width.map { min(single, $0) } ?? widest
        var frame = Frame()
        frame.size = CGSize(width: max(0, boxWidth.rounded(.up)), height: ascent + descent + Double(lines.count - 1) * lineHeight)
        frame.firstBaseline = ascent
        frame.lastBaseline = ascent + Double(lines.count - 1) * lineHeight
        frame.lines = lines.enumerated().map { index, entry in
            let room = frame.size.width - entry.width
            let x: Double = switch textAlign {
            case .start: 0
            case .center: room / 2
            case .end: room
            }
            return Line(line: entry.line, x: x, baseline: ascent + Double(index) * lineHeight, width: entry.width)
        }
        return frame
    }

    /// The width of the text with no wrapping: its widest line between line feeds.
    private func unwrappedWidth(_ typesetter: CTTypesetter, _ string: NSString) -> Double {
        var widest = 0.0
        var start = 0
        while start < string.length {
            var end = string.range(of: "\n", range: NSRange(location: start, length: string.length - start)).location
            if end == NSNotFound { end = string.length }
            let line = CTTypesetterCreateLine(typesetter, CFRange(location: start, length: end - start))
            widest = max(widest, CTLineGetTypographicBounds(line, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(line))
            start = end + 1
        }
        return widest
    }

    /// Draws the lines into a context whose origin is the box's top left corner, y down.
    func draw(in context: CGContext, width: Double, color: CGColor) {
        let frame = frame(width: width, color: color)
        context.saveGState()
        // Plain grey-scale glyphs at sub-pixel positions, as an iPhone draws text. Without this a
        // Mac thickens the strokes ("font smoothing"), and renders made on one look bolder.
        context.setShouldSmoothFonts(false)
        context.setAllowsFontSubpixelPositioning(true)
        context.setShouldSubpixelPositionFonts(true)
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        for line in frame.lines {
            // Android puts half the letter spacing before each letter and half after.
            context.textPosition = CGPoint(x: line.x + tracking / 2, y: line.baseline)
            CTLineDraw(line.line, context)
            if let textDecoration, line.width > 0 {
                // Android's stock line: a 1/18 em stroke, 6/21 em above the baseline or 1/9 em below.
                let thickness = size / 18
                let offset = textDecoration == .lineThrough ? -size * 6 / 21 : size / 9
                context.setFillColor(color)
                context.fill(CGRect(x: line.x, y: line.baseline + offset - thickness / 2, width: line.width, height: thickness))
            }
        }
        context.restoreGState()
    }
}

/// Sizes the text's box for the width on offer and gives it its baselines.
private struct TextBox: Layout {
    let paragraph: TextParagraph

    /// Lines are broken for a whole number of points, so the drawing, which only knows the box
    /// it was placed in (moved onto the pixel grid by then), breaks them at the same width.
    private func frame(_ proposal: ProposedViewSize) -> TextParagraph.Frame {
        let width = proposal.width.flatMap { $0.isFinite ? (Double($0) + 0.01).rounded(.down) : nil }
        return paragraph.frame(width: width)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        frame(proposal).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            subview.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
        }
    }

    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? {
        let frame = paragraph.frame(width: Double(bounds.width).rounded())
        if guide == .firstTextBaseline { return bounds.minY + frame.firstBaseline }
        if guide == .lastTextBaseline { return bounds.minY + frame.lastBaseline }
        return nil
    }
}

/// The drawn lines. The colour is animatable data, so a colour change inside an animation fades.
private struct TextDrawing: View, Animatable {
    let paragraph: TextParagraph
    var color: Color.Resolved

    nonisolated var animatableData: Color.Resolved.AnimatableData {
        get { color.animatableData }
        set { color.animatableData = newValue }
    }

    var body: some View {
        Canvas { context, size in
            context.withCGContext { paragraph.draw(in: $0, width: Double(size.width).rounded(), color: color.cgColor) }
        }
    }
}

extension KeptTextStyle {
    /// The size `KeptText` takes for `text` in a box `width` points wide (nil: one line, as wide as
    /// the text wants). For a screen that has to size something else around a text before it is laid
    /// out, where Android measures the text in a second layout pass.
    public func measure(text: String, width: Double?, fontScale: Double = 1, maxLines: Int? = nil) -> CGSize {
        TextParagraph(
            spans: AnnotatedString(text).spans, style: self, fontScale: fontScale, textAlign: .start, textDecoration: nil,
            softWrap: true, maxLines: maxLines, overflow: .clip
        ).frame(width: width).size
    }
}
