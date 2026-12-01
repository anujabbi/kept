import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import KeptUI

/// Port of `LauncherIconTest`, for what it protects on iPhone. The Daybreak icon (issue #155) is
/// one flat picture here, `ios/App/Assets.xcassets/AppIcon.appiconset/icon-1024.png`, which iOS
/// masks itself; Android's is three layers (background, foreground, monochrome) a launcher masks
/// its own way. The picture is the Android art on its 108-unit canvas (`docs/ios/icon`).
///
/// Not ported, as they test the Android layers: `sheet48` and `sheet108` (goldens of the layers
/// under a circle, a squircle and a rounded square, and of the themed icon), `roundIconIsTheSameDrawing`
/// (there is no second icon) and `monochromeIsOneColourWithTheFaceCutOut` (the asset has no tinted
/// variant).
struct AppIconTests {
    private static let iconSet = Goldens.root.appendingPathComponent("ios/App/Assets.xcassets/AppIcon.appiconset")
    private static let icon = iconSet.appendingPathComponent("icon-1024.png")

    /// Not in the Android test: what the App Store asks of the one icon an iPhone app ships. It is
    /// 1024 pixels square and opaque, and the asset catalog names it and nothing else.
    @Test func theAppIconIsOne1024SquareImageWithNoAlphaChannel() throws {
        let source = try #require(CGImageSourceCreateWithURL(Self.icon as CFURL, nil), "no icon at \(Self.icon.path)")
        #expect(CGImageSourceGetCount(source) == 1)
        #expect(CGImageSourceGetType(source) as String? == "public.png")
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect(properties[kCGImagePropertyPixelWidth] as? Int == 1024)
        #expect(properties[kCGImagePropertyPixelHeight] as? Int == 1024)
        #expect(properties[kCGImagePropertyHasAlpha] as? Bool != true, "App Store icons must have no alpha channel")
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect([CGImageAlphaInfo.none, .noneSkipLast, .noneSkipFirst].contains(image.alphaInfo), "\(image.alphaInfo)")

        struct Contents: Decodable {
            struct Image: Decodable, Equatable {
                var filename: String?
                var idiom: String
                var platform: String?
                var size: String
            }

            var images: [Image]
        }
        let contents = try JSONDecoder().decode(Contents.self, from: Data(contentsOf: Self.iconSet.appendingPathComponent("Contents.json")))
        #expect(contents.images == [Contents.Image(filename: "icon-1024.png", idiom: "universal", platform: "ios", size: "1024x1024")])
    }

    /// Android checks its foreground layer against the 33dp safe zone of a 72dp icon, inside which
    /// no launcher mask cuts. The art is drawn there at 2/3 of its size, so on the icon's own
    /// 108-unit canvas, which is the whole of this picture, the zone is a circle of 49.5 units. It
    /// lies well inside the iPhone's rounded mask too, whose corners start further out than that.
    @Test func faceSproutAndFlowerSitInsideTheSafeZone() throws {
        let source = try #require(CGImageSourceCreateWithURL(Self.icon as CFURL, nil), "no icon at \(Self.icon.path)")
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        guard let bmp = GoldenPixels(image) else {
            Issue.record("the icon could not be drawn")
            return
        }
        let scale = Double(bmp.width) / 108
        let important: [String: (r: Int, g: Int, b: Int)] = [
            "eyes and mouth": (0x1E, 0x1B, 0x3C), "blush": (0xFF, 0x9E, 0xB5), "petals": (0xFF, 0x8F, 0xB0), "flower centre": (0xFF, 0xD2, 0x5E),
            "left leaf": (0x2F, 0xA8, 0x66), "right leaf": (0x5C, 0xCB, 0x86), "stem": (0x21, 0x8A, 0x52),
        ]
        var found: [String: Int] = [:]
        var farthest = 0.0
        let centre = 54.0 * scale
        for y in 0..<bmp.height {
            for x in 0..<bmp.width {
                guard bmp.alpha(x, y) == 255, let name = important.first(where: { bmp.distance(x, y, from: $0.value) <= 4 })?.key else { continue }
                found[name, default: 0] += 1
                let dx = Double(x) + 0.5 - centre, dy = Double(y) + 0.5 - centre
                farthest = max(farthest, (dx * dx + dy * dy).squareRoot() / scale)
            }
        }
        #expect(Set(found.keys) == Set(important.keys), "every part was drawn")
        #expect(farthest <= 49.5, "farthest face/flower pixel is \(String(format: "%.1f", farthest)) units from centre; safe zone radius is 49.5")
    }
}
