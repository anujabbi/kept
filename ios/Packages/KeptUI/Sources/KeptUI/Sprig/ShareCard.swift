// Port of core/ui/sprig/ShareCard.kt.

import CoreGraphics
import CoreText
import Foundation
import ImageIO
import KeptCore
import SwiftUI
import UniformTypeIdentifiers

/// Renders a 1080x1350 share card and gets it ready for the system share sheet. It shows no app usage.
public enum ShareCard {
    public struct Content: Equatable, Sendable {
        public var spec: SprigSpec
        public var headline: String
        public var subline: String
        public var footer: String

        public init(spec: SprigSpec, headline: String, subline: String, footer: String = "KEPT · Keep Every Promise Today") {
            self.spec = spec
            self.headline = headline
            self.subline = subline
            self.footer = footer
        }
    }

    /// What the share sheet is given: the card as a PNG file, and the text that goes with it.
    public struct Shared: Equatable, Sendable {
        public let file: URL
        public let text: String

        public init(file: URL, text: String) {
            self.file = file
            self.text = text
        }
    }

    public enum ShareError: Error {
        case notRendered
        case notWritten(URL)
    }

    public static let width = 1080
    public static let height = 1350

    /// The analytics event `share` reports.
    public static let event = "share_card_generated"

    /// Draws the card: a cream page, a white card with a dawn panel that Sprig stands in, in the
    /// outfit of its form, and the headline and subline in ink. `face` is the bold display
    /// face; without one (tests, a missing font) the system bold is used.
    ///
    /// Nil only if the system cannot make the image.
    @MainActor
    public static func render(content: Content, face: KeptFont? = nil) -> CGImage? {
        let renderer = ImageRenderer(content: Card(content: content, face: face))
        renderer.scale = 1
        renderer.isOpaque = true
        renderer.proposedSize = ProposedViewSize(width: Double(width), height: Double(height))
        return renderer.cgImage
    }

    /// Renders the card in the display face, writes it as `share/kept_<now>.png` in the caches
    /// folder and returns it with the share text, "{headline} · {subline}", for the share sheet.
    ///
    /// The event is reported from here rather than at the call sites, so another place to share
    /// from cannot be added without the event coming with it (issue #10): `capture` is the app's
    /// analytics, called with `event` once the card is ready.
    @MainActor
    public static func share(content: Content, capture: (String) -> Void) throws -> Shared {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return try share(content: content, capture: capture, directory: caches.appendingPathComponent("share", isDirectory: true))
    }

    @MainActor
    static func share(content: Content, capture: (String) -> Void, directory: URL) throws -> Shared {
        guard let image = render(content: content, face: .displayExtrabold) else { throw ShareError.notRendered }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("kept_\(Int(Date().timeIntervalSince1970 * 1000)).png")
        guard let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw ShareError.notWritten(file)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw ShareError.notWritten(file) }
        capture(event)
        return Shared(file: file, text: "\(content.headline) · \(content.subline)")
    }

    public static func formHeadline(form: SprigForm, streak: Int) -> String {
        switch form {
        case .sprig: "Day \(streak) with Sprig"
        default: "Sprig became \(form.displayName)"
        }
    }

    /// The card as a view, one point to the pixel.
    private struct Card: View {
        let content: Content
        let face: KeptFont?

        var body: some View {
            let content = content
            let face = face
            Canvas(opaque: true) { context, _ in
                draw(content: content, face: face, in: context)
            }
            .frame(width: Double(width), height: Double(height))
        }
    }

    private static func draw(content: Content, face: KeptFont?, in context: GraphicsContext) {
        let w = Double(width)
        let h = Double(height)

        context.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)), with: .color(DaybreakColors.cream))
        let card = Path(roundedRect: CGRect(x: 72, y: 72, width: w - 144, height: h - 144), cornerRadius: 56, style: .circular)
        context.fill(card, with: .color(DaybreakColors.white))
        context.stroke(card, with: .color(DaybreakColors.line), lineWidth: 3)

        // The dawn panel Sprig stands in. Sprig's body is clipped at the bottom of its box, so
        // the box sits on the panel's bottom edge.
        let panelTop = 120.0
        let panelBottom = 880.0
        let panel = Path(roundedRect: CGRect(x: 120, y: panelTop, width: w - 240, height: panelBottom - panelTop), cornerRadius: 40, style: .circular)
        context.fill(panel, with: .color(Sky.dawn))

        let sprig = 640.0
        var standing = context
        standing.translateBy(x: (w - sprig) / 2, y: panelBottom - sprig)
        standing.drawSprig(spec: content.spec, size: CGSize(width: sprig, height: sprig))

        text(content.headline, baseline: 1010, size: 76, colour: DaybreakColors.ink, face: face, in: context)
        text(content.subline, baseline: 1080, size: 40, colour: DaybreakColors.muted, face: face, in: context)
        text(content.footer, baseline: 1210, size: 30, colour: DaybreakColors.faint, face: face, letterSpacing: 0.08, in: context)
    }

    /// One line centred on the card with its baseline at `baseline`. `letterSpacing` is in ems.
    private static func text(
        _ string: String, baseline: Double, size: Double, colour: Color, face: KeptFont?, letterSpacing: Double = 0, in context: GraphicsContext
    ) {
        let font = face?.ctFont(size: size)
            ?? CTFontCreateUIFontForLanguage(.emphasizedSystem, size, nil)
            ?? CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
        let spacing = letterSpacing * size
        var attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): colour.resolve(in: context.environment).cgColor,
        ]
        if spacing != 0 { attributes[NSAttributedString.Key(kCTKernAttributeName as String)] = spacing }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attributes))
        // Core Text puts the spacing after every glyph, the last one too. Android puts half of it
        // on each side of a glyph, so its line starts half a space further right.
        let lineWidth = CTLineGetTypographicBounds(line, nil, nil, nil)
        let x = Double(width) / 2 - lineWidth / 2 + spacing / 2
        context.withCGContext { cg in
            // The context's y axis points down; text is drawn the right way up by flipping it back.
            cg.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            cg.textPosition = CGPoint(x: x, y: baseline)
            CTLineDraw(line, cg)
        }
    }
}
