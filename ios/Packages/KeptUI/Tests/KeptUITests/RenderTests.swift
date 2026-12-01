import SwiftUI
import Testing
@testable import KeptUI

@MainActor
struct RenderTests {
    @Test func rendersAViewToAPngAtTheAskedSize() throws {
        let view = Text("Habits first.")
            .font(KeptFont.displayExtrabold.font(size: 40))
            .foregroundStyle(DaybreakColors.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Sky.dawn)
        let rendered = try Render.png(view, width: 300, height: 120, scale: 2, name: "render-smoke")
        #expect(rendered.image.width == 600)
        #expect(rendered.image.height == 240)
        #expect(FileManager.default.fileExists(atPath: rendered.url.path))
    }
}
