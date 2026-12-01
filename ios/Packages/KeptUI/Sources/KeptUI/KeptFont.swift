import CoreGraphics
import CoreText
import Foundation
import SwiftUI

/// The five Bricolage Grotesque cuts the Android app ships (`app/src/main/res/font`).
///
/// All five files carry the same PostScript name, "BricolageGrotesque-96ptExtraBold": they are
/// static instances cut from the variable font without being renamed. Android loads a font by its
/// file, so it never notices. iOS finds a registered font by name, where the five would collide.
/// So these fonts are never registered: each cut is read from its file and made into a font directly.
public enum KeptFont: String, CaseIterable, Sendable {
    case medium = "bricolage_grotesque_medium"
    case semibold = "bricolage_grotesque_semibold"
    case bold = "bricolage_grotesque_bold"
    case extrabold = "bricolage_grotesque_extrabold"
    /// The display cut, for headline, page title and timer styles.
    case displayExtrabold = "bricolage_grotesque_display_extrabold"

    /// False only if the font file is missing from the bundle; text then falls back to the system font.
    public var isBundled: Bool { Self.files.fonts[self] != nil }

    public func ctFont(size: CGFloat) -> CTFont {
        guard let graphicsFont = Self.files.fonts[self] else {
            return CTFontCreateUIFontForLanguage(.system, size, nil) ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
        }
        return CTFontCreateWithGraphicsFont(graphicsFont, size, nil, nil)
    }

    public func font(size: CGFloat) -> Font { Font(ctFont(size: size)) }

    /// `CGFont` is immutable once created, so sharing the loaded files across threads is safe.
    private struct Files: @unchecked Sendable {
        let fonts: [KeptFont: CGFont]
    }

    private static let files = Files(fonts: Dictionary(uniqueKeysWithValues: allCases.compactMap { cut in
        guard let url = Bundle.module.url(forResource: cut.rawValue, withExtension: "ttf"),
              let provider = CGDataProvider(url: url as CFURL),
              let font = CGFont(provider) else { return nil }
        return (cut, font)
    }))
}
