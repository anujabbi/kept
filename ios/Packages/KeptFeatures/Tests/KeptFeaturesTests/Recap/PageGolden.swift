import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import Testing
import UniformTypeIdentifiers
@testable import KeptUI

/// A page drawn the way an Android screenshot test draws it, laid over the golden of the same name.
@MainActor
enum PageGolden {
    struct Result {
        /// The share of pixels more than the tolerance apart, 0 to 1.
        let share: Double
        let ours: GoldenPixels
        let theirs: GoldenPixels
    }

    /// Draws `content` at the golden's size and at `fontScale`, writes `<name>.png` and
    /// `<name>_diff.png` to the render folder, and says how far the two are apart.
    ///
    /// The size comes from the golden's pixels. Android's "412 × 915dp" screen is 1081 × 2401
    /// pixels, a little under 412 × 915: a page that reads its width in whole dp sees 411 there.
    @discardableResult
    static func compare(_ name: String, fontScale: Double = 1, @ViewBuilder content: () -> some View) throws -> Result {
        // Guards, not `#require`: Swift Testing describes every value in a required expression,
        // and describing ten million bytes takes minutes.
        guard let golden = Goldens.golden(name), let theirs = GoldenPixels(golden) else { throw Failure.missing("the golden \(name)") }
        let size = size(of: golden)
        try Shot.page(name, fontScale: fontScale, width: size.width, height: size.height, content: content)
        guard let mine = load(Render.directory.appendingPathComponent("\(name).png")), let ours = GoldenPixels(mine) else {
            throw Failure.missing("the render of \(name)")
        }
        guard let difference = ours.difference(from: theirs) else {
            throw Failure.missing("a render the size of the golden \(name): \(ours.width) × \(ours.height) against \(theirs.width) × \(theirs.height)")
        }
        if let map = difference.map.image { write(map, Render.directory.appendingPathComponent("\(name)_diff.png")) }
        print("golden \(name): \(String(format: "%.3f", difference.share * 100))% of pixels apart")
        return Result(share: difference.share, ours: ours, theirs: theirs)
    }

    /// The golden's size in points.
    static func size(of golden: CGImage) -> (width: Double, height: Double) {
        (Double(golden.width) / Goldens.density, Double(golden.height) / Goldens.density)
    }

    /// The size in points of the Android screen a golden named `name` was taken on.
    static func size(_ name: String) throws -> (width: Double, height: Double) {
        guard let golden = Goldens.golden(name) else { throw Failure.missing("the golden \(name)") }
        return size(of: golden)
    }

    enum Failure: Error {
        case missing(String)
    }

    static func load(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    static func write(_ image: CGImage, _ url: URL) {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
    }
}
