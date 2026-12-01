import CoreGraphics
import Foundation
import ImageIO
import KeptCore
import KeptLockCore
@testable import KeptLockUI
import KeptUI
import SwiftUI
import Testing

/// The folder of the shield configuration extension, where the fallback icons are bundled from.
private let shieldConfigFolder = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("ShieldConfig", isDirectory: true)

private func decode(_ data: Data) -> CGImage? {
    CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
}

/// The image's pixels as RGBA bytes.
private func pixels(_ image: CGImage) -> [UInt8] {
    var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
    bytes.withUnsafeMutableBytes { buffer in
        let context = CGContext(
            data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    }
    return bytes
}

/// The share of bytes that differ by more than `tolerance` levels. The tolerance leaves room for
/// another macOS smoothing an edge a little differently; a change to the art moves far more.
private func difference(_ a: CGImage, _ b: CGImage, tolerance: Int = 48) -> Double {
    guard a.width == b.width, a.height == b.height else { return 1 }
    let (left, right) = (pixels(a), pixels(b))
    let differing = zip(left, right).filter { abs(Int($0) - Int($1)) > tolerance }.count
    return Double(differing) / Double(left.count)
}

/// The Sprig the shield shows, and the copies the shield configuration extension bundles.
@MainActor
struct ShieldIconTests {
    private let side = Int(ShieldIconWriter.points * ShieldIconWriter.scale)

    @Test func eachIconIsASquarePNGWithSprigInIt() throws {
        for icon in ShieldIcon.allCases {
            let data = try #require(ShieldIconWriter.png(form: .bloom, icon: icon))
            let image = try #require(decode(data))
            #expect(image.width == side)
            #expect(image.height == side)
            let bytes = pixels(image)
            // The corners are outside the disc and clear; the middle is drawn.
            #expect(bytes[3] == 0)
            #expect(bytes[(side / 2 * side + side / 2) * 4 + 3] == 255)
        }
    }

    @Test func thePosesAndTheFormsDifferAndAWiltedSprigIsDrawnWilted() throws {
        let onGuard = try #require(ShieldIconWriter.image(form: .bloom, icon: .guard))
        let asleep = try #require(ShieldIconWriter.image(form: .bloom, icon: .sleep))
        let sprout = try #require(ShieldIconWriter.image(form: .sprig, icon: .guard))
        let wilted = try #require(ShieldIconWriter.image(form: .bloom, wilted: true, icon: .guard))
        #expect(difference(onGuard, asleep) > 0.002)
        #expect(difference(onGuard, sprout) > 0.002)
        #expect(difference(onGuard, wilted) > 0.02)
        #expect(difference(onGuard, try #require(ShieldIconWriter.image(form: .bloom, icon: .guard))) == 0, "the same drawing twice")
    }

    /// The copies in `ios/ShieldConfig/` are what the shield shows before the app has drawn any.
    /// Run with `KEPT_WRITE_SHIELD_ICONS=1` to draw them again after changing the art.
    @Test func theBundledFallbacksAreBloomAsDrawnNow() throws {
        for icon in ShieldIcon.allCases {
            let file = shieldConfigFolder.appendingPathComponent(icon.fileName)
            let fresh = try #require(ShieldIconWriter.png(form: .bloom, icon: icon))
            if ProcessInfo.processInfo.environment["KEPT_WRITE_SHIELD_ICONS"] == "1" {
                try fresh.write(to: file, options: .atomic)
            }
            let bundled = try #require(try? Data(contentsOf: file), "missing \(file.path)")
            let (now, then) = (try #require(decode(fresh)), try #require(decode(bundled)))
            #expect(difference(now, then) < 0.002, "\(icon.fileName) is out of date")
        }
    }

    @Test func theIconsAreWrittenOnceForAFormAndAgainWhenItChanges() throws {
        let surface = ShieldSurface(directory: FileManager.default.temporaryDirectory.appendingPathComponent("kept-shield-icons-\(UUID().uuidString)"))
        #expect(ShieldIconWriter.update(form: .sprig, surface: surface))
        let first = try Data(contentsOf: surface.iconURL(.guard))
        #expect(decode(first) != nil)
        #expect(FileManager.default.fileExists(atPath: surface.iconURL(.sleep).path))
        #expect(!ShieldIconWriter.update(form: .sprig, surface: surface), "already drawn for this form")
        #expect(ShieldIconWriter.update(form: .bud, surface: surface))
        #expect(try Data(contentsOf: surface.iconURL(.guard)) != first)
        #expect(ShieldIconWriter.update(form: .bud, wilted: true, surface: surface), "wilting is a change too")
        // The state follows Sprig's own: the form its streak gives, and whether it is wilted.
        #expect(!ShieldIconWriter.update(sprig: SprigState(streakDays: 3, wilted: true), surface: surface))
        #expect(ShieldIconWriter.update(sprig: SprigState(streakDays: 7), surface: surface))
        // A missing file is drawn again even though the form has not changed.
        try FileManager.default.removeItem(at: surface.iconURL(.sleep))
        #expect(ShieldIconWriter.update(sprig: SprigState(streakDays: 7), surface: surface))
        #expect(!ShieldIconWriter.update(form: .sprig, surface: nil), "nowhere to write")
    }
}

/// The shield's colours are KeptUI's tokens, written out for an extension that cannot link KeptUI.
struct ShieldPaletteTests {
    @Test func theShieldsColoursAreTheLockScreensTokens() {
        #expect(Color(argb: ShieldPalette.background) == Sky.night)
        #expect(Color(argb: ShieldPalette.title) == DaybreakColors.skyTextLight)
        #expect(Color(argb: ShieldPalette.subtitle) == LockPalette.soft)
        #expect(Color(argb: ShieldPalette.primaryButton) == DaybreakColors.skyTextLight)
        #expect(Color(argb: ShieldPalette.primaryButtonLabel) == DaybreakColors.ink)
        #expect(Color(argb: ShieldPalette.secondaryButtonLabel) == LockPalette.soft)
    }
}
