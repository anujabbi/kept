import SwiftUI

/// A vector icon: SVG paths on a square view box, each filled, stroked or both. It stands in for
/// the Android `ImageVector`, so `DaybreakIcons` and `HabitIcons` hand out the same values and
/// the components take the same `icon:` parameters.
///
/// A part painted with `.content` takes the icon's tint (or, with no tint, the foreground style
/// around it); a part with its own colour keeps it unless the icon is tinted.
public struct ImageVector: Equatable, Sendable {
    public enum Paint: Equatable, Sendable {
        /// The tint, else the surrounding foreground style: Android's black, which `Icon` tints.
        case content
        case color(Color)
    }

    public struct Part: Equatable, Sendable {
        public let path: Path
        public let fill: Paint?
        public let stroke: Paint?
        public let strokeLineWidth: Double
        public let strokeLineCap: CGLineCap
        public let strokeLineJoin: CGLineJoin

        /// `d` is SVG path data in view-box units.
        public init(
            _ d: String,
            fill: Paint? = nil,
            stroke: Paint? = nil,
            strokeLineWidth: Double = 0,
            strokeLineCap: CGLineCap = .butt,
            strokeLineJoin: CGLineJoin = .miter
        ) {
            path = SVGPath.path(d)
            self.fill = fill
            self.stroke = stroke
            self.strokeLineWidth = strokeLineWidth
            self.strokeLineCap = strokeLineCap
            self.strokeLineJoin = strokeLineJoin
        }
    }

    public let name: String
    /// The size the icon is drawn at when nothing sizes it, in points.
    public let defaultWidth: Double
    public let defaultHeight: Double
    public let viewportWidth: Double
    public let viewportHeight: Double
    public let parts: [Part]

    public init(name: String, defaultWidth: Double = 24, defaultHeight: Double = 24, viewportWidth: Double = 24, viewportHeight: Double = 24, parts: [Part]) {
        self.name = name
        self.defaultWidth = defaultWidth
        self.defaultHeight = defaultHeight
        self.viewportWidth = viewportWidth
        self.viewportHeight = viewportHeight
        self.parts = parts
    }

    /// Draws the icon scaled to fit `rect`, centred. A `tint` paints every part in that colour.
    public func draw(in context: GraphicsContext, rect: CGRect, tint: Color? = nil) {
        guard viewportWidth > 0, viewportHeight > 0 else { return }
        let scale = min(rect.width / viewportWidth, rect.height / viewportHeight)
        let transform = CGAffineTransform(
            a: scale, b: 0, c: 0, d: scale,
            tx: rect.midX - viewportWidth * scale / 2, ty: rect.midY - viewportHeight * scale / 2
        )
        func shading(_ paint: Paint) -> GraphicsContext.Shading {
            if let tint { return .color(tint) }
            switch paint {
            case .content: return .foreground
            case .color(let color): return .color(color)
            }
        }
        for part in parts {
            let path = part.path.applying(transform)
            if let fill = part.fill { context.fill(path, with: shading(fill)) }
            if let stroke = part.stroke {
                context.stroke(path, with: shading(stroke), style: StrokeStyle(lineWidth: part.strokeLineWidth * scale, lineCap: part.strokeLineCap, lineJoin: part.strokeLineJoin))
            }
        }
    }
}

/// Draws an `ImageVector`, as the Android `Icon` does. It fills the frame it is given, keeping
/// its shape, so size it with `.frame(width:height:)` where the Android code has
/// `Modifier.size(…)`; with no frame its ideal size is the vector's own (24pt).
///
/// - `tint` nil draws the icon as authored: line icons in the foreground style around them,
///   duotone icons and the Google mark in their own colours (Android's `Color.Unspecified`).
/// - `contentDescription` nil hides the icon from VoiceOver, as it does from TalkBack.
public struct Icon: View {
    private let imageVector: ImageVector
    private let contentDescription: String?
    private let tint: Color?

    public init(_ imageVector: ImageVector, contentDescription: String? = nil, tint: Color? = nil) {
        self.imageVector = imageVector
        self.contentDescription = contentDescription
        self.tint = tint
    }

    public var body: some View {
        let canvas = Canvas { context, size in
            imageVector.draw(in: context, rect: CGRect(origin: .zero, size: size), tint: tint)
        }
        .frame(idealWidth: imageVector.defaultWidth, idealHeight: imageVector.defaultHeight)
        if let contentDescription {
            canvas.accessibilityElement().accessibilityLabel(contentDescription).accessibilityAddTraits(.isImage)
        } else {
            canvas.accessibilityHidden(true)
        }
    }
}
