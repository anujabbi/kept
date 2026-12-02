import SwiftUI
import Testing
@testable import KeptUI

/// Every icon on one sheet (`ui_icons.png`), to hold beside how the Android goldens draw them.
@MainActor
struct IconRenderTests {
    private static let line: [(String, ImageVector)] = [
        ("Today", DaybreakIcons.Today), ("Sprig", DaybreakIcons.Sprig), ("Settings", DaybreakIcons.Settings),
        ("Warning", DaybreakIcons.Warning), ("Clock", DaybreakIcons.Clock), ("Plus", DaybreakIcons.Plus),
        ("Check", DaybreakIcons.Check), ("Camera", DaybreakIcons.Camera), ("Flame", DaybreakIcons.Flame),
        ("Shield", DaybreakIcons.Shield), ("Phone", DaybreakIcons.Phone), ("Lock", DaybreakIcons.Lock),
        ("Back", DaybreakIcons.Back), ("Close", DaybreakIcons.Close), ("Chevron", DaybreakIcons.Chevron),
        ("Search", DaybreakIcons.Search),
    ]
    private static let habitKeys = ["run", "book", "music", "study", "tidy", "sleep", "write", "water", "gym"]
    private static let duotone: [(String, ImageVector)] = [
        ("Growth", DaybreakIcons.Growth), ("Padlock", DaybreakIcons.Padlock), ("ShieldDuo", DaybreakIcons.ShieldDuo),
        ("Wilt", DaybreakIcons.Wilt), ("StreakFlame", DaybreakIcons.StreakFlame), ("Ticket", DaybreakIcons.Ticket),
        ("GoogleMark", GoogleMark),
    ]

    private func tile(_ name: String, _ icon: ImageVector, tint: Color?) -> some View {
        VStack(spacing: 4) {
            Icon(icon, tint: tint).frame(width: 48, height: 48)
            KeptText(name, style: KeptTypography.labelSmall, color: DaybreakColors.muted, maxLines: 1)
        }
        .frame(width: 64)
    }

    private func row(_ title: String, _ icons: [(String, ImageVector)], tint: Color?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Note(title)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(64), spacing: 8), count: 5), alignment: .leading, spacing: 12) {
                ForEach(Array(icons.enumerated()), id: \.offset) { _, entry in tile(entry.0, entry.1, tint: tint) }
            }
        }
    }

    @Test func everyIconOnOneSheet() throws {
        let pixels = try Shot.page("ui_icons", height: nil) {
            VStack(alignment: .leading, spacing: 12) {
                row("Line icons, 24-unit grid, tinted ink.", Self.line, tint: DaybreakColors.ink)
                row("Habit icons (DaybreakIcons.habit), tinted purple.", Self.habitKeys.compactMap { key in DaybreakIcons.habit(key).map { (key, $0) } }, tint: DaybreakColors.purple)
                row("Habit icons (HabitIcons.of, Material outlined), tinted purple.", HabitIcons.all, tint: DaybreakColors.purple)
                row("Duotone icons and the Google mark, in their own colours.", Self.duotone, tint: nil)
            }
            .padding(20)
        }
        #expect(pixels.height > 600)
    }

    @Test func everyKeyHasAnIcon() {
        #expect(Self.habitKeys.allSatisfy { DaybreakIcons.habit($0) != nil })
        #expect(DaybreakIcons.habit("calm") == nil && DaybreakIcons.habit("art") == nil && DaybreakIcons.habit("star") == nil)
        #expect(HabitIcons.all.map(\.0) == ["run", "book", "sleep", "music", "study", "tidy", "water", "gym", "calm", "art", "write", "star"])
        #expect(HabitIcons.of("nope") == HabitIcons.of("star"))
        // The Daybreak line icon where the design draws one, else the Material one.
        #expect(HabitIcons.daybreak("run") == DaybreakIcons.habit("run"))
        #expect(HabitIcons.daybreak("calm") == HabitIcons.of("calm"))
        for (_, icon) in HabitIcons.all + Self.line + Self.duotone {
            #expect(!icon.parts.isEmpty && icon.parts.allSatisfy { !$0.path.isEmpty }, "\(icon.name)")
        }
    }

    @Test func lineIconsKeepTheAndroidStrokes() {
        func widths(_ icon: ImageVector) -> Set<Double> { Set(icon.parts.map(\.strokeLineWidth)) }
        for (name, icon) in Self.line {
            #expect(icon.parts.allSatisfy { $0.fill == nil && $0.stroke == .content && $0.strokeLineCap == .round && $0.strokeLineJoin == .round }, "\(name)")
            #expect(icon.viewportWidth == 24 && icon.viewportHeight == 24)
        }
        #expect(widths(DaybreakIcons.Today) == [2.2] && widths(DaybreakIcons.Plus) == [2.6] && widths(DaybreakIcons.Check) == [3.4])
        #expect(widths(DaybreakIcons.Back) == [2.4] && widths(DaybreakIcons.Lock) == [2.6] && widths(DaybreakIcons.Camera) == [2.2])
        #expect(DaybreakIcons.Today.parts.count == 2 && DaybreakIcons.Settings.parts.count == 3)
        for (name, icon) in Self.duotone.dropLast() {
            #expect(icon.parts.allSatisfy { $0.strokeLineWidth == 1.8 && $0.strokeLineCap == .round && $0.strokeLineJoin == .round }, "\(name)")
        }
        // The flame's hot core is filled, not outlined.
        #expect(DaybreakIcons.StreakFlame.parts[1].stroke == nil)
        #expect(GoogleMark.viewportWidth == 48 && GoogleMark.parts.count == 4 && GoogleMark.parts.allSatisfy { $0.stroke == nil })
    }

    /// `circle(cx, cy, r)` writes the two half-circle arcs the Android builder writes.
    @Test func aCircleIsTwoArcs() {
        let sun = DaybreakIcons.Today.parts[0].path.boundingRect
        #expect(abs(sun.minX - 8) < 0.01 && abs(sun.maxX - 16) < 0.01 && abs(sun.minY - 9) < 0.01 && abs(sun.maxY - 17) < 0.01)
    }

    @Test func habitTemplatesAreTheAndroidOnes() {
        #expect(HabitTemplates.list.map(\.title) == ["Exercise", "Read", "Practice", "Study", "Tidy room"])
        #expect(HabitTemplates.list.map(\.subtitle) == ["30 min", "10 pages", "20 min", "45 min", "photo proof"])
        #expect(HabitTemplate(title: "Stretch", iconKey: "calm", proofType: .manual, targetValue: 1, unit: "time").subtitle == "time")
    }
}
