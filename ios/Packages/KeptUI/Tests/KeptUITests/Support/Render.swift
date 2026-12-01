import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Renders a view to a PNG so a person (or a session checking its own work) can look at it beside
/// the Android screenshot. Works under `swift test` on a Mac: no simulator and no app needed.
///
/// Files go to `$KEPT_RENDER_DIR` if set, else a `kept-render` folder in the temporary directory.
@MainActor
enum Render {
    static var directory: URL {
        if let path = ProcessInfo.processInfo.environment["KEPT_RENDER_DIR"], !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return FileManager.default.temporaryDirectory.appendingPathComponent("kept-render", isDirectory: true)
    }

    /// Lays `view` out at `width` × `height` points (its own height when nil) and writes
    /// `<name>.png` at `scale` pixels per point. Returns the file and the image.
    @discardableResult
    static func png(_ view: some View, width: CGFloat, height: CGFloat? = nil, scale: CGFloat = 2, name: String) throws -> (url: URL, image: CGImage) {
        let renderer = ImageRenderer(content: view.frame(width: width, height: height).environment(\.colorScheme, .light))
        renderer.scale = scale
        guard let image = renderer.cgImage else { throw RenderError.noImage(name) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("\(name).png")
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw RenderError.cannotWrite(url)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw RenderError.cannotWrite(url) }
        return (url, image)
    }

    enum RenderError: Error {
        case noImage(String)
        case cannotWrite(URL)
    }
}
