import SwiftUI
@testable import KeptUI

/// A render the way every Android screenshot is taken (`Shot` in `PartsSheet.kt`): the theme with
/// reduce motion on, a cream page of 412 × 915 points, a font scale, at 2.625 pixels per point.
/// The PNG then lines up pixel for pixel with the golden of the same name in
/// `app/src/test/screenshots/`.
@MainActor
enum Shot {
    static let width = 412.0
    static let height = 915.0
    static let scale = 2.625

    @discardableResult
    static func page(_ name: String, fontScale: Double = 1, width: Double = width, height: Double? = height, @ViewBuilder content: () -> some View) throws -> Pixels {
        let view = KeptTheme(reduceMotion: true) {
            content()
                .frame(maxWidth: .infinity, maxHeight: height == nil ? nil : .infinity, alignment: .topLeading)
                .background(DaybreakColors.cream)
        }
        .environment(\.keptFontScale, fontScale)
        .environment(\.keptStaticRender, true)
        // Lay out on the golden's pixel grid, as a phone lays out on its own.
        .environment(\.displayScale, scale)
        let image = try Render.png(view, width: width, height: height.map { CGFloat($0) }, scale: scale, name: name).image
        return Pixels(image, scale: scale)
    }
}

/// A section of the parts sheet, laid out like `A18-Parts`: 20pt sides, 8pt between parts.
struct Sheet<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .padding(.horizontal, 20).padding(.vertical, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct Note: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        KeptText(text, style: DaybreakType.smallLabel, color: DaybreakColors.faint)
            .padding(EdgeInsets(top: 10, leading: 4, bottom: 0, trailing: 4))
    }
}
