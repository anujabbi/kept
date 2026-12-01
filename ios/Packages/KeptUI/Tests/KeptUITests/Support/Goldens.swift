import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
@testable import KeptUI

/// The Android app's screenshots, for laying beside what this package draws: the Roborazzi goldens
/// in `app/src/test/screenshots` and the phone captures in `docs/ios/phase0/shots`.
enum Goldens {
    /// The repository root, seven folders up from this file.
    static let root: URL = {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<7 { url.deleteLastPathComponent() }
        return url
    }()

    /// A Roborazzi golden by its file name without the extension, or nil if it is not there.
    static func golden(_ name: String) -> CGImage? {
        load(root.appendingPathComponent("app/src/test/screenshots/\(name).png"))
    }

    /// A capture from the reference phone, 1080 × 2400.
    static func shot(_ name: String) -> CGImage? {
        load(root.appendingPathComponent("docs/ios/phase0/shots/\(name).png"))
    }

    private static func load(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// The goldens were taken at 420dpi: 2.625 pixels to the dp.
    static let density = 2.625
}

/// An image as sRGB bytes, to compare two renderings pixel by pixel.
struct GoldenPixels {
    let width: Int
    let height: Int
    /// RGBA, premultiplied, row by row from the top.
    var bytes: [UInt8]

    /// `image` drawn over white, or with `clear` over nothing, keeping its alpha.
    init?(_ image: CGImage, clear: Bool = false) {
        width = image.width
        height = image.height
        bytes = [UInt8](repeating: clear ? 0 : 255, count: width * height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(
                      data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else { return false }
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        if !drawn { return nil }
    }

    private init(width: Int, height: Int, bytes: [UInt8]) {
        self.width = width
        self.height = height
        self.bytes = bytes
    }

    /// How far the pixel at (`x`, `y`) is from `colour`, as the largest difference in any channel.
    func distance(_ x: Int, _ y: Int, from colour: (r: Int, g: Int, b: Int)) -> Int {
        let i = (y * width + x) * 4
        return max(abs(Int(bytes[i]) - colour.r), abs(Int(bytes[i + 1]) - colour.g), abs(Int(bytes[i + 2]) - colour.b))
    }

    func colour(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int) {
        let i = (y * width + x) * 4
        return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
    }

    func alpha(_ x: Int, _ y: Int) -> Int { Int(bytes[(y * width + x) * 4 + 3]) }

    /// Where the biggest Sprig in a screenshot is, roughly: the middle of its body and the top of
    /// its dome, and the width of the body, all in pixels. Found from the widest run of `body`
    /// colour in the top 60% of the picture. The straight sides of the body are 88 units apart, so
    /// the width is at most 88 units' worth: anti-aliasing and whatever stands in front trim it.
    func sprigBody(_ body: (r: Int, g: Int, b: Int)) -> (middle: Double, top: Int, width: Int)? {
        var best = (length: 0, x: 0, y: 0)
        for y in stride(from: 0, to: height * 6 / 10, by: 3) {
            var run = 0
            for x in 0..<width {
                if distance(x, y, from: body) <= 3 {
                    run += 1
                    if run > best.length, run < width * 9 / 10 { best = (run, x - run + 1, y) }
                } else {
                    run = 0
                }
            }
        }
        guard best.length > 20 else { return nil }
        var top = best.y
        for x in stride(from: best.x + best.length / 4, to: best.x + best.length * 3 / 4, by: 2) {
            for y in stride(from: best.y, through: max(0, best.y - best.length * 5 / 4), by: -1) where distance(x, y, from: body) <= 3 {
                top = min(top, y)
            }
        }
        return (Double(best.x) + Double(best.length) / 2, top, best.length)
    }

    var image: CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }

    /// Where `self` and `other` (the same size) differ: white where they agree, darker red the
    /// further apart, and the share of pixels more than `tolerance` (of 255) apart in any channel.
    func difference(from other: GoldenPixels, tolerance: Int = 40) -> (map: GoldenPixels, share: Double)? {
        guard width == other.width, height == other.height else { return nil }
        var out = [UInt8](repeating: 255, count: bytes.count)
        var apart = 0
        for i in stride(from: 0, to: bytes.count, by: 4) {
            let d = max(
                abs(Int(bytes[i]) - Int(other.bytes[i])), abs(Int(bytes[i + 1]) - Int(other.bytes[i + 1])), abs(Int(bytes[i + 2]) - Int(other.bytes[i + 2]))
            )
            if d > tolerance { apart += 1 }
            let shade = UInt8(max(0, 255 - min(255, d * 3)))
            out[i] = 255
            out[i + 1] = shade
            out[i + 2] = shade
        }
        return (GoldenPixels(width: width, height: height, bytes: out), Double(apart) / Double(width * height))
    }
}

/// An Android crop, this package's render of the same thing and where they differ.
struct Comparison {
    let name: String
    let android: CGImage
    let ios: CGImage
    let map: CGImage?
    let share: Double
}

/// The three pictures of a `Comparison` side by side.
struct ComparisonRow: View {
    let comparison: Comparison
    var width = 200.0
    /// False when the two were not compared pixel by pixel, only laid side by side.
    var measured = true

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(measured ? "\(comparison.name): \(String(format: "%.3f", comparison.share * 100))% of pixels apart" : comparison.name)
                .font(.system(size: 10, weight: .semibold)).foregroundStyle(DaybreakColors.muted)
            HStack(spacing: 8) {
                picture(comparison.android)
                picture(comparison.ios)
                if let map = comparison.map { picture(map) }
            }
        }
    }

    private func picture(_ image: CGImage) -> some View {
        Image(decorative: image, scale: 1).resizable().interpolation(.high).frame(width: width, height: width * Double(image.height) / Double(image.width))
    }
}

extension ImageRenderer where Content: View {
    /// `view` as an image at `scale` pixels to the point.
    @MainActor
    static func image(_ view: Content, scale: Double) -> CGImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        return renderer.cgImage
    }
}
