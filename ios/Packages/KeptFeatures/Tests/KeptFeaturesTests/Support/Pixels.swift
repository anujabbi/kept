import CoreGraphics
import SwiftUI

/// The pixels of a rendered view, for checks that have to look at what was drawn.
struct Pixels {
    let width: Int
    let height: Int
    /// Pixels per point.
    let scale: Double
    private let data: [UInt8]

    init(_ image: CGImage, scale: Double) {
        width = image.width
        height = image.height
        self.scale = scale
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        data = bytes
    }

    /// 0xAARRGGBB at a pixel.
    func argb(x: Int, y: Int) -> UInt32 {
        let i = (y * width + x) * 4
        return UInt32(data[i + 3]) << 24 | UInt32(data[i]) << 16 | UInt32(data[i + 1]) << 8 | UInt32(data[i + 2])
    }

    /// 0xAARRGGBB at a point.
    func argb(atX x: Double, y: Double) -> UInt32 {
        argb(x: min(width - 1, max(0, Int(x * scale))), y: min(height - 1, max(0, Int(y * scale))))
    }

    /// True when the pixel is opaque and dark: text drawn in black.
    func isInk(x: Int, y: Int) -> Bool {
        let i = (y * width + x) * 4
        return data[i + 3] > 128 && data[i] < 128
    }

    /// The vertical runs of rows that hold ink, as (top, bottom) in points.
    var inkRuns: [(top: Double, bottom: Double)] {
        var runs: [(Double, Double)] = []
        var start: Int?
        for y in 0..<height {
            let ink = (0..<width).contains { isInk(x: $0, y: y) }
            if ink, start == nil { start = y }
            if !ink, let from = start {
                runs.append((Double(from) / scale, Double(y) / scale))
                start = nil
            }
        }
        if let from = start { runs.append((Double(from) / scale, Double(height) / scale)) }
        return runs
    }
}
