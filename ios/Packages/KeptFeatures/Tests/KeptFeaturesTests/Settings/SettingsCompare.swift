import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
@testable import KeptFeatures
@testable import KeptUI

/// Draws a Settings page the way its Android screenshot test does and lays the result beside the
/// golden of the same name: `ios_<golden>.png` (what this package draws), `cmp_<golden>.png`
/// (golden, this package, and where they differ) and `<golden>.txt` (the share of pixels more than
/// 40 of 255 apart), all in `Render.directory`.
///
/// A golden taken after scrolling (`scrolledFrom` names the golden of the page before it scrolled)
/// is matched by drawing the page tall enough to show everything, then cutting from it what a
/// screen scrolled that far would show: the part that stays put at the top, the scrolled body at
/// the offset that fits the golden best (or at its end), and the part that stays put at the bottom
/// (the tab bar).
@MainActor
enum SettingsCompare {
    static let density = 2.625

    /// The share of pixels apart, or nil when there is no golden of that name.
    @discardableResult
    static func page(
        _ golden: String, fontScale: Double = 1, width: Double = Shot.width, height: Double = Shot.height,
        scrolledFrom unscrolled: String? = nil, toEnd: Bool = false, bottom: Double = 0, tail: Double = 0, @ViewBuilder content: () -> some View
    ) throws -> Double? {
        let view = content()
        let name = "ios_\(golden)"
        try Shot.page(name, fontScale: fontScale, width: width, height: height) { view }
        guard let android = goldenImage(golden).flatMap({ GoldenPixels($0) }) else { return nil }
        guard var mine = load(Render.directory.appendingPathComponent("\(name).png")).flatMap({ fitted($0, to: android) }) else { return nil }
        if let unscrolled, let before = goldenImage(unscrolled).flatMap({ GoldenPixels($0) }) {
            // 8pt is a whole number of pixels, so the tall drawing lies on the same pixel grid.
            let tallHeight = height + 8 * 300
            try Shot.page("\(name)_tall", fontScale: fontScale, width: width, height: tallHeight) { view }
            let tallURL = Render.directory.appendingPathComponent("\(name)_tall.png")
            if let tall = load(tallURL).flatMap({ image in
                // The same pixel off the right edge as the short drawing.
                image.cropping(to: CGRect(x: 0, y: 0, width: min(image.width, mine.width), height: image.height)).flatMap { GoldenPixels($0) }
            }) {
                mine = scroll(mine, tall: tall, toMatch: android, from: before, bottom: Int((bottom * density).rounded(.up)), tail: Int((tail * density).rounded()), toEnd: toEnd)
                if let image = mine.image { write(image, to: Render.directory.appendingPathComponent("\(name).png")) }
            }
            try? FileManager.default.removeItem(at: tallURL)
        }
        guard let difference = mine.difference(from: android) else {
            try "size \(mine.width)x\(mine.height) is not the golden's \(android.width)x\(android.height)\n"
                .write(to: Render.directory.appendingPathComponent("\(golden).txt"), atomically: true, encoding: .utf8)
            return nil
        }
        if let a = android.image, let b = mine.image, let map = difference.map.image {
            write(sideBySide([a, b, map]), to: Render.directory.appendingPathComponent("cmp_\(golden).png"))
        }
        try String(format: "%.2f\n", difference.share * 100)
            .write(to: Render.directory.appendingPathComponent("\(golden).txt"), atomically: true, encoding: .utf8)
        return difference.share
    }

    /// A drawing with no golden to hold it against: written as `ios_<name>.png`, to look at.
    static func look(_ name: String, fontScale: Double = 1, width: Double = Shot.width, height: Double? = Shot.height, @ViewBuilder content: () -> some View) throws {
        try Shot.page("ios_\(name)", fontScale: fontScale, width: width, height: height, content: content)
    }

    /// The golden by name: from `KEPT_BRANCH_GOLDENS` first (the goldens of a branch not merged
    /// yet, copied to a folder), else from `app/src/test/screenshots`.
    static func goldenImage(_ name: String) -> CGImage? {
        if let folder = ProcessInfo.processInfo.environment["KEPT_BRANCH_GOLDENS"], !folder.isEmpty,
           let image = load(URL(fileURLWithPath: folder, isDirectory: true).appendingPathComponent("\(name).png")) {
            return image
        }
        return Goldens.golden(name)
    }

    /// The drawing as pixels. 412 × 915pt at 2.625 is 1081.5 × 2401.9 pixels: Android's screen
    /// drops the fraction and this package's renderer rounds it up, so the extra row and column go.
    private static func fitted(_ image: CGImage, to golden: GoldenPixels) -> GoldenPixels? {
        let extraWidth = image.width - golden.width, extraHeight = image.height - golden.height
        guard (0...1).contains(extraWidth), (0...1).contains(extraHeight), extraWidth + extraHeight > 0,
              let cut = image.cropping(to: CGRect(x: 0, y: 0, width: golden.width, height: golden.height)) else { return GoldenPixels(image) }
        return GoldenPixels(cut)
    }

    private static func load(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private static func write(_ image: CGImage?, to url: URL) {
        guard let image, let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
    }

    /// Eight numbers per row of pixels, one for each eighth of its width: enough to tell where a
    /// row of one picture is in another.
    private static let bands = 8

    private static func rows(_ p: GoldenPixels) -> [Int] {
        var out = [Int](repeating: 0, count: p.height * bands)
        p.bytes.withUnsafeBufferPointer { bytes in
            for y in 0..<p.height {
                let start = y * p.width * 4
                for x in 0..<p.width {
                    let i = start + x * 4
                    out[y * bands + x * bands / p.width] += Int(bytes[i]) + Int(bytes[i + 1]) * 2 + Int(bytes[i + 2]) * 3
                }
            }
        }
        return out
    }

    private static func rowDistance(_ a: [Int], _ y: Int, _ b: [Int], _ z: Int) -> Int {
        var sum = 0
        for band in 0..<bands { sum += abs(a[y * bands + band] - b[z * bands + band]) }
        return sum
    }

    /// The row numbers averaged over the rows around each, 15 in all. Down a long page the two
    /// drawings drift a few pixels apart (a text box here and there differs by a fraction of a
    /// point); smoothed rows still find each other.
    private static func smoothed(_ rows: [Int]) -> [Int] {
        let count = rows.count / bands
        var out = [Int](repeating: 0, count: rows.count)
        for band in 0..<bands {
            var sum = 0
            var window = 0
            for y in 0..<min(7, count) {
                sum += rows[y * bands + band]
                window += 1
            }
            for y in 0..<count {
                if y + 7 < count {
                    sum += rows[(y + 7) * bands + band]
                    window += 1
                }
                if y - 8 >= 0 {
                    sum -= rows[(y - 8) * bands + band]
                    window -= 1
                }
                out[y * bands + band] = sum / window
            }
        }
        return out
    }

    /// `short` (the page as first drawn) scrolled to where `golden` is, with rows taken from `tall`.
    /// `before` is the golden of the same page before it was scrolled: the rows the two goldens share
    /// at the top are what stays put there. `tail` is the empty room a page keeps under its last line, in pixels: it can scroll that far.
    /// `toEnd` scrolls as far as the page goes instead of looking for the best fit.
    private static func scroll(
        _ short: GoldenPixels, tall: GoldenPixels, toMatch golden: GoldenPixels, from before: GoldenPixels, bottom: Int, tail: Int, toEnd: Bool
    ) -> GoldenPixels {
        guard short.width == golden.width, short.height == golden.height, tall.width == short.width, tall.height > short.height,
              before.width == golden.width, before.height == golden.height else { return short }
        let g = rows(golden), b = rows(before), t = rows(tall)
        // What stays put at the top: the rows the golden shares with the golden of the unscrolled page.
        var top = 0
        while top < short.height - bottom, rowDistance(g, top, b, top) == 0 { top += 1 }
        let last = short.height - bottom
        if top >= last { return short }
        // The page's last line: the tall drawing is empty from there down to what stays put at the bottom.
        var end = tall.height - bottom - 64
        while end > last, rowDistance(t, end, t, tall.height - bottom - 64) == 0 { end -= 1 }
        let limit = max(min(end + 1 + tail, tall.height - bottom) - last, 0)
        var best = (offset: limit, cost: Int.max)
        if !toEnd {
            // The offset at which most of the tall page's rows fit the golden's. A row that does not
            // fit at all (one the iPhone page has and Android's does not) counts no more than `cap`,
            // so it cannot outweigh the rows that do.
            let wanted = smoothed(g), offered = smoothed(t)
            let cap = short.width * 40
            wanted.withUnsafeBufferPointer { w in
                offered.withUnsafeBufferPointer { o in
                    for offset in 0...limit {
                        var cost = 0
                        var y = top
                        while y < last, cost < best.cost {
                            var row = 0
                            let a = y * bands, b = (y + offset) * bands
                            for band in 0..<bands { row += abs(w[a + band] - o[b + band]) }
                            cost += min(row, cap)
                            y += 3
                        }
                        if cost < best.cost { best = (offset, cost) }
                    }
                }
            }
        }
        var out = short
        let rowBytes = short.width * 4
        for y in top..<last {
            let from = (y + best.offset) * rowBytes
            out.bytes.replaceSubrange(y * rowBytes..<(y + 1) * rowBytes, with: tall.bytes[from..<from + rowBytes])
        }
        for y in last..<short.height {
            let from = (tall.height - (short.height - y)) * rowBytes
            out.bytes.replaceSubrange(y * rowBytes..<(y + 1) * rowBytes, with: tall.bytes[from..<from + rowBytes])
        }
        return out
    }

    /// The pictures in a row, each 360 pixels wide, on white.
    private static func sideBySide(_ images: [CGImage]) -> CGImage? {
        guard let first = images.first else { return nil }
        let width = 360
        let height = width * first.height / first.width
        let gap = 12
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: images.count * (width + gap) - gap, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        context.interpolationQuality = .high
        for (index, image) in images.enumerated() {
            context.draw(image, in: CGRect(x: index * (width + gap), y: 0, width: width, height: height))
        }
        return context.makeImage()
    }
}
