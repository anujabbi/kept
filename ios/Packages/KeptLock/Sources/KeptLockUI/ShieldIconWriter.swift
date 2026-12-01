import CoreGraphics
import Foundation
import ImageIO
import KeptCore
import KeptLockCore
import KeptUI
import SwiftUI
import UniformTypeIdentifiers

/// Draws the Sprig that Apple's shield shows, and stores it where the shield configuration
/// extension reads it (`ShieldSurface`).
///
/// A shield has room for one small image and cannot run KEPT's drawing code: the extension that
/// configures it has a few megabytes and must not link KeptUI. So the app draws Sprig here, in
/// the form it has now, once for each pose the shield uses (on guard, and asleep for night
/// lockdown), and writes two PNG files. The extension bundles a Bloom of each for before the app
/// has drawn any (`ios/ShieldConfig/`, checked by `ShieldIconTests`).
///
/// The picture is the lock screen in small: a round patch of the lock's sky with Sprig standing
/// behind the hill, as on Android's lock screen.
@MainActor
public enum ShieldIconWriter {
    /// The image is square, this many points across.
    public static let points = ShieldIconSpec.points
    /// Pixels to the point: an iPhone's 3.
    public static let scale = ShieldIconSpec.scale

    /// Draws both icons for Sprig as `sprig` has it and stores them, unless the stored ones were
    /// already drawn from the same form and wilt. Call it when the app starts and whenever
    /// Sprig's state changes. True when it wrote.
    @discardableResult
    public static func update(sprig: SprigState, surface: ShieldSurface? = .shared) -> Bool {
        update(form: sprig.form, wilted: sprig.wilted, surface: surface)
    }

    @discardableResult
    public static func update(form: SprigForm, wilted: Bool = false, surface: ShieldSurface? = .shared) -> Bool {
        guard let surface else { return false }
        let state = "\(form.id)-\(wilted ? "wilted" : "fresh")-\(Int(points))@\(Int(scale))-v\(artVersion)"
        let present = ShieldIcon.allCases.allSatisfy { FileManager.default.fileExists(atPath: surface.iconURL($0).path) }
        if present, surface.readIconState() == state { return false }
        do {
            for icon in ShieldIcon.allCases {
                guard let data = png(form: form, wilted: wilted, icon: icon) else { return false }
                try surface.writeIcon(data, icon)
            }
            // Last, so a write that stopped half way is done again next time.
            try surface.writeIconState(state)
            return true
        } catch {
            return false
        }
    }

    /// One icon as PNG data, or nil if the system cannot make the image.
    public static func png(form: SprigForm, wilted: Bool = false, icon: ShieldIcon) -> Data? {
        guard let image = image(form: form, wilted: wilted, icon: icon) else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    public static func image(form: SprigForm, wilted: Bool = false, icon: ShieldIcon) -> CGImage? {
        let renderer = ImageRenderer(content: ShieldSprig(spec: SprigSpec(form: form, pose: icon.pose, wilted: wilted)).frame(width: points, height: points))
        renderer.scale = scale
        renderer.isOpaque = false
        return renderer.cgImage
    }

    /// Raise this when `ShieldSprig` is drawn differently, so phones draw their stored icons again.
    private static let artVersion = 1
}

/// Sprig behind the lock screen's hill, in a circle of its sky.
struct ShieldSprig: View {
    let spec: SprigSpec

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let disc = Path(ellipseIn: CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side))
            context.clip(to: disc)
            // A step up the lock's sky ramp from the shield's own background, so the disc shows.
            context.fill(disc, with: .color(Sky.lockRamp[3]))

            // Sprig's art is a square that the body runs out of at the bottom; the hill covers
            // where it is cut, as it does on the lock screen.
            let sprig = side * 0.66
            var standing = context
            standing.translateBy(x: (size.width - sprig) / 2, y: (size.height - side) / 2 + side * 0.25)
            standing.drawSprig(spec: spec, size: CGSize(width: sprig, height: sprig))

            // The hill: the top of a wide ellipse, its crest a little under Sprig's eyes' height.
            let crest = (size.height - side) / 2 + side * 0.74
            let hill = Path(ellipseIn: CGRect(x: size.width / 2 - side * 1.1, y: crest, width: side * 2.2, height: side * 1.2))
            context.fill(hill, with: .color(Sky.lockGround))
        }
    }
}
