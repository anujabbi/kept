import CoreText
import SwiftUI
import Testing
@testable import KeptUI

/// `KeptText` against what Android does with the same text: where the lines break, where the
/// baselines sit and how big the box is.
@MainActor
struct KeptTextTests {
    private static let margin = 30.0
    private static let scale = 4.0

    private func paragraph(_ text: String, _ style: KeptTextStyle, maxLines: Int? = nil, overflow: TextOverflow = .clip, softWrap: Bool = true, align: TextAlign = .start) -> TextParagraph {
        TextParagraph(spans: [.init(text)], style: style, fontScale: 1, textAlign: align, textDecoration: nil, softWrap: softWrap, maxLines: maxLines, overflow: overflow)
    }

    /// Renders the view on white with a margin and returns its size and the rows that hold ink.
    private func render(_ view: some View, width: Double, name: String = "kepttext-probe") throws -> (size: CGSize, pixels: Pixels) {
        let framed = view.padding(Self.margin).frame(maxWidth: .infinity, alignment: .topLeading).background(Color.white)
        let image = try Render.png(framed, width: width + 2 * Self.margin, scale: Self.scale, name: name).image
        return (CGSize(width: Double(image.width) / Self.scale - 2 * Self.margin, height: Double(image.height) / Self.scale - 2 * Self.margin), Pixels(image, scale: Self.scale))
    }

    // MARK: Line breaks

    /// Android fills each line; it does not move a word down to keep the last word company.
    @Test func aLineTakesEveryWordThatFits() {
        let title = paragraph("What habits will you keep?", DaybreakType.pageTitle).frame(width: 364)
        #expect(title.lines.count == 2)
        // "What habits will you" is on the first line: it is wider than "What habits will".
        #expect(title.lines[0].width > DaybreakType.pageTitle.width(text: "What habits will") + 20)
        #expect(abs(title.lines[1].width - DaybreakType.pageTitle.width(text: "keep?")) < 1)

        let hint = paragraph("After this, apps open and the day is missed", DaybreakType.caption).frame(width: 226)
        #expect(hint.lines.count == 2)
        #expect(abs(hint.lines[1].width - DaybreakType.caption.width(text: "missed")) < 1)
    }

    @Test func aLineBreaksExactlyWhenTheNextWordNoLongerFits() {
        let style = DaybreakType.body
        let text = "Sprig keeps watch"
        let full = style.width(text: text)
        #expect(paragraph(text, style).frame(width: (full + 1).rounded(.up)).lines.count == 1)
        let wrapped = paragraph(text, style).frame(width: (full - 1).rounded(.down))
        #expect(wrapped.lines.count == 2)
        #expect(abs(wrapped.lines[0].width - style.width(text: "Sprig keeps")) < 0.5)
    }

    @Test func aLineFeedStartsANewLineAndATrailingOneAnEmptyLine() {
        let style = DaybreakType.display
        #expect(paragraph("Habits first.\nThen your phone.", style).frame(width: nil).lines.count == 2)
        #expect(paragraph("Habits first.\nThen your phone.", style).frame(width: 1000).lines.count == 2)
        #expect(paragraph("One\n", style).frame(width: nil).lines.count == 2)
        #expect(paragraph("", style).frame(width: nil).lines.count == 1)
    }

    @Test func aNonBreakingSpaceKeepsItsWordsTogether() {
        let style = DaybreakType.body
        let width = (max(style.width(text: "Read 10"), style.width(text: "10 pages")) + 2).rounded(.up)
        let spaced = paragraph("Read 10 pages", style).frame(width: width)
        #expect(spaced.lines.count == 2)
        #expect(abs(spaced.lines[0].width - style.width(text: "Read 10")) < 0.5)
        let joined = paragraph("Read 10\u{00A0}pages", style).frame(width: width)
        #expect(joined.lines.count == 2)
        #expect(abs(joined.lines[0].width - style.width(text: "Read")) < 0.5)
    }

    // MARK: The box

    @Test func theBoxIsAndroids() {
        for (name, style) in [("display", DaybreakType.display), ("headline", DaybreakType.headline), ("pageTitle", DaybreakType.pageTitle), ("timer", DaybreakType.timer), ("body", DaybreakType.body), ("caption", DaybreakType.caption), ("button", DaybreakType.button)] {
            for lines in 1...3 {
                let frame = paragraph(Array(repeating: "H", count: lines).joined(separator: "\n"), style).frame(width: nil)
                let height = Double(lines - 1) * style.lineHeight + 1.2 * style.fontSize
                #expect(abs(frame.size.height - height) < 0.01, "\(name) × \(lines)")
                #expect(abs(frame.firstBaseline - 0.93 * style.fontSize) < 0.01, "\(name) × \(lines)")
                #expect(abs(frame.lastBaseline - (0.93 * style.fontSize + Double(lines - 1) * style.lineHeight)) < 0.01, "\(name) × \(lines)")
            }
        }
    }

    /// The same, in pixels: where the ink of each line really ends up.
    @Test func theDrawnBaselinesAreAndroids() throws {
        for (name, style) in [("display", DaybreakType.display), ("headline", DaybreakType.headline), ("body", DaybreakType.body), ("rowTitle", DaybreakType.rowTitle)] {
            let got = try render(KeptText("H\nH\nH", style: style), width: 200)
            #expect(abs(got.size.height - (2 * style.lineHeight + 1.2 * style.fontSize)) <= 0.5, "\(name): height \(got.size.height)")
            let baselines = got.pixels.inkRuns.map { $0.bottom - Self.margin }
            #expect(baselines.count == 3, "\(name): \(baselines)")
            for (line, baseline) in baselines.enumerated() {
                let want = 0.93 * style.fontSize + Double(line) * style.lineHeight
                #expect(abs(baseline - want) <= 0.5, "\(name) line \(line): \(baseline), Android \(want)")
            }
        }
    }

    @Test func oneLineIsAsWideAsItsWordsAndWrappedTextTakesTheRoom() throws {
        let style = DaybreakType.body
        let text = "Sprig keeps watch and reminds you when it matters."
        let single = style.width(text: text)
        // A hair of slack: the typesetter's width for the whole line and the sum of its words differ in the last digits.
        #expect(abs(paragraph(text, style).frame(width: 500).size.width - single) < 1.01)
        #expect(abs(paragraph(text, style).frame(width: nil).size.width - single) < 1.01)
        #expect(paragraph(text, style).frame(width: 500).size.width >= single - 0.01)
        #expect(paragraph(text, style).frame(width: 200).size.width == 200)
        let wrapped = try render(KeptText(text, style: style), width: 200)
        #expect(wrapped.size.height > 2 * style.lineHeight)
        // Asked for its ideal size, it stays on one line.
        #expect(abs(try render(KeptText(text, style: style).fixedSize(), width: 200).size.height - 1.2 * style.fontSize) <= 0.5)
    }

    @Test func theFontScaleScalesTheBox() throws {
        let style = DaybreakType.headline
        let got = try render(KeptText("H\nH", style: style).environment(\.keptFontScale, 2), width: 300)
        #expect(abs(got.size.height - (style.scaledLineHeight(fontScale: 2) + 1.2 * style.scaledFontSize(fontScale: 2))) <= 0.5)
    }

    // MARK: Limits, alignment, decoration, colour

    @Test func maxLinesCutsTheTextAndAnEllipsisEndsIt() {
        let style = DaybreakType.rowTitle
        let text = "Practise the piano for a very long time every single day of the week"
        let all = paragraph(text, style).frame(width: 160)
        #expect(all.lines.count > 2)
        let clipped = paragraph(text, style, maxLines: 2).frame(width: 160)
        #expect(clipped.lines.count == 2)
        #expect(abs(clipped.size.height - (style.lineHeight + 1.2 * style.fontSize)) < 0.01)
        #expect(abs(clipped.lines[1].width - all.lines[1].width) < 0.01, "clipped text keeps the second line's words")
        let ended = paragraph(text, style, maxLines: 2, overflow: .ellipsis).frame(width: 160)
        #expect(ended.lines.count == 2)
        #expect(ended.lines[1].width <= 160 && ended.lines[1].width > all.lines[1].width - 12)
        let glyphs = (CTLineGetGlyphRuns(ended.lines[1].line) as? [CTRun] ?? []).reduce(0) { $0 + CTRunGetGlyphCount($1) }
        #expect(glyphs > 3)
        // Text that fits its limit is left alone.
        #expect(paragraph("Read", style, maxLines: 2, overflow: .ellipsis).frame(width: 160).lines.count == 1)
    }

    /// A stack asks every child what it does with no room at all; the answer is one line, at once.
    @Test func noWidthAtAllIsNotBrokenIntoLetters() {
        let frame = paragraph("Sprig keeps watch and reminds you when it matters.", DaybreakType.body).frame(width: 0)
        #expect(frame.lines.count == 1)
        #expect(frame.size.width == 0)
    }

    @Test func softWrapOffKeepsOneLine() {
        let style = DaybreakType.body
        let text = "All set and ready to go"
        let frame = paragraph(text, style, softWrap: false).frame(width: 60)
        #expect(frame.lines.count == 1)
        #expect(frame.size.width == 60)
        #expect(abs(frame.lines[0].width - style.width(text: text)) < 0.5)
    }

    @Test func linesAlignInTheBox() {
        let style = DaybreakType.body
        let text = "Sprig keeps watch and reminds you"
        let start = paragraph(text, style, align: .start).frame(width: 150)
        let centre = paragraph(text, style, align: .center).frame(width: 150)
        let end = paragraph(text, style, align: .end).frame(width: 150)
        #expect(start.lines.allSatisfy { $0.x == 0 })
        for (c, e) in zip(centre.lines, end.lines) {
            #expect(abs(c.x - (150 - c.width) / 2) < 0.01)
            #expect(abs(e.x + e.width - 150) < 0.01)
        }
    }

    private func colours(_ view: some View) throws -> Set<UInt32> {
        let pixels = try render(view, width: 300).pixels
        var seen: Set<UInt32> = []
        for y in stride(from: 0, to: pixels.height, by: 2) { for x in stride(from: 0, to: pixels.width, by: 2) { seen.insert(pixels.argb(x: x, y: y)) } }
        return seen
    }

    @Test func textIsDrawnInItsColourAndBoldPartsInInk() throws {
        let red: UInt32 = 0xFFA3_2D2D
        let ink: UInt32 = 0xFF1E_1B3C
        #expect(try colours(KeptText("Hello", style: DaybreakType.headline, color: DaybreakColors.danger)).contains(red))
        let sentence = boldParts([("From ", false), ("11:00 pm", true), (" on.", false)])
        #expect(sentence.text == "From 11:00 pm on.")
        #expect(sentence.spans[1] == AnnotatedString.Span("11:00 pm", fontWeight: .bold, color: DaybreakColors.ink))
        #expect(sentence.spans[0] == AnnotatedString.Span("From "))
        let seen = try colours(KeptText(sentence, style: DaybreakType.headline, color: DaybreakColors.danger))
        #expect(seen.contains(red) && seen.contains(ink))
        // The bold span is set in the bold cut, so the sentence is wider than in the base weight alone.
        let plain = TextParagraph(spans: [.init("11:00 pm")], style: DaybreakType.body, fontScale: 1, textAlign: .start, textDecoration: nil, softWrap: true, maxLines: nil, overflow: .clip)
        let bold = TextParagraph(spans: [.init("11:00 pm", fontWeight: .bold)], style: DaybreakType.body, fontScale: 1, textAlign: .start, textDecoration: nil, softWrap: true, maxLines: nil, overflow: .clip)
        #expect(bold.frame(width: nil).lines[0].width > plain.frame(width: nil).lines[0].width + 1)
    }

    /// A struck-through title has ink across the gap between its words, at the height Android strikes at.
    @Test func lineThroughCrossesTheWholeLine() throws {
        let style = DaybreakType.headline
        func gapInk(_ decoration: TextDecoration?) throws -> Bool {
            let pixels = try render(KeptText("H H", style: style, textDecoration: decoration), width: 300).pixels
            // The middle of the gap between the two letters, 6/21 em above the baseline.
            let x = Self.margin + style.width(text: "H H") / 2
            let y = Self.margin + 0.93 * style.fontSize - style.fontSize * 6 / 21
            return pixels.isInk(x: Int(x * Self.scale), y: Int(y * Self.scale))
        }
        #expect(try gapInk(.lineThrough))
        #expect(try !gapInk(nil))
    }

    @Test func textOffersItsBaselinesToAStack() throws {
        // Two sizes on one first baseline: the bottoms of the two letters line up.
        let row = HStack(alignment: .firstTextBaseline, spacing: 20) {
            KeptText("H", style: DaybreakType.display)
            KeptText("H", style: DaybreakType.caption)
        }
        let pixels = try render(row, width: 300).pixels
        func bottom(fromX: Double, toX: Double) -> Int {
            var last = 0
            for y in 0..<pixels.height { for x in Int(fromX * Self.scale)..<Int(toX * Self.scale) where pixels.isInk(x: x, y: y) { last = y } }
            return last
        }
        let big = bottom(fromX: Self.margin, toX: Self.margin + 40)
        let small = bottom(fromX: Self.margin + 50, toX: Self.margin + 90)
        #expect(abs(big - small) <= 2, "\(big) and \(small)")
    }
}
