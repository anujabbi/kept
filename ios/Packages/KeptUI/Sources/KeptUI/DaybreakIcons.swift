// Port of core/ui/DaybreakIcons.kt.

import SwiftUI

/// The line icons the Daybreak design source draws inline (24-unit view box, round caps and
/// joins). Paths are copied from the `.dc.html` files; tint them with `Icon(_, tint: …)`.
public enum DaybreakIcons {
    /// Tab bar, Today: a sun on the horizon (`Main`).
    public static let Today: ImageVector = stroke("Today", 2.2, circle(12, 13, 4), "M12 3v2M4.5 6.5l1.5 1.5M19.5 6.5L18 8M3 20h18")

    /// Tab bar, Sprig: a sprout (`Main`).
    public static let Sprig: ImageVector = stroke("Sprig", 2.2, "M12 21v-9M12 12c-4 0-6-2-6-6 4 0 6 2 6 6zM12 15c3.5 0 5.5-2 5.5-5.5-3.5 0-5.5 2-5.5 5.5z")

    /// Tab bar, Settings: two sliders (`Main`).
    public static let Settings: ImageVector = stroke("Settings", 2.2, "M4 7h10M18 7h2M4 17h2M10 17h10", circle(16, 7, 2), circle(8, 17, 2))

    /// "Lock is off" banner (`A18-Parts`).
    public static let Warning: ImageVector = stroke("Warning", 2.2, "M12 3l9.5 17H2.5z", "M12 10v4M12 17.5v.01")

    /// "Too late" banner (`A18-Parts`).
    public static let Clock: ImageVector = stroke("Clock", 2.2, circle(12, 12, 8.5), "M12 7.5V12l3 2")

    /// "Add your first habit" tile (`A18-Parts`).
    public static let Plus: ImageVector = stroke("Plus", 2.6, "M12 5v14M5 12h14")

    /// The tick inside a done habit dot (`A18-Parts`).
    public static let Check: ImageVector = stroke("Check", 3.4, "M5 12.5l4.5 4.5L19 7.5")

    /// "Snap photo" on a photo habit (`A18-Parts`).
    public static let Camera: ImageVector = stroke("Camera", 2.2, "M4 8h3l2-3h6l2 3h3v11H4z", circle(12, 13, 3.5))

    /// Streak pill (`Main`).
    public static let Flame: ImageVector = stroke("Flame", 2.4, "M12 3c1 4 5 5 5 10a5 5 0 0 1-10 0c0-2 1-3 2-4 0 2 1 3 2 3 0-3 0-6 1-9z")

    /// "Shield ready" (`Main`).
    public static let Shield: ImageVector = stroke("Shield", 2.4, "M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z")

    /// Lock screen, "Phone" (`A3-Lock`).
    public static let Phone: ImageVector = stroke("Phone", 2.4, "M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a2 2 0 0 1-2 2A16 16 0 0 1 3 6a2 2 0 0 1 2-2z")

    /// Lock screen, the "Weekly goal" chip (weekly goals mockup 3).
    public static let Lock: ImageVector = stroke("Lock", 2.6, "M7 11h10a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2v-6a2 2 0 0 1 2-2z", "M8 11V8a4 4 0 0 1 8 0v3")

    /// The back arrow in a page header (`A10`–`A14`).
    public static let Back: ImageVector = stroke("Back", 2.4, "M15 5l-7 7 7 7")

    /// Add a habit's close button, "Cancel" (`A9-Habit-edit`).
    public static let Close: ImageVector = stroke("Close", 2.4, "M6 6l12 12M18 6L6 18")

    /// A Settings row's chevron (`A7-Settings`).
    public static let Chevron: ImageVector = stroke("Chevron", 2.4, "M9 5l7 7-7 7")

    /// The search field's magnifier (`A12-Exceptions`).
    public static let Search: ImageVector = stroke("Search", 2.4, circle(11, 11, 6), "M20 20l-4-4")

    /// The onboarding habit presets' icons (`A10-Onb-Habits`), by habit icon key. Keys the design
    /// draws no icon for return nil; callers fall back to `HabitIcons`.
    public static func habit(_ iconKey: String) -> ImageVector? { habitIcons[iconKey] }

    private static let habitIcons: [String: ImageVector] = [
        "run": stroke("Run", 2.2, "M13 4a1.5 1.5 0 1 0 .01 0M7 21l3-6 3 2v4M10 15l1-5 4 2 3-1M11 10l-3 1-1 3"),
        "book": stroke("Book", 2.2, "M4 5c3-1 6-1 8 1v13c-2-2-5-2-8-1zM20 5c-3-1-6-1-8 1v13c2-2 5-2 8-1z"),
        "music": stroke("Music", 2.2, "M9 18V5l11-2v13M9 18a3 3 0 1 1-6 0 3 3 0 0 1 6 0zM20 16a3 3 0 1 1-6 0 3 3 0 0 1 6 0z"),
        "study": stroke("Study", 2.2, "M2 9l10-5 10 5-10 5zM6 11v5c3 2 9 2 12 0v-5"),
        "tidy": stroke("Tidy", 2.2, "M14 3l-4 9M7 12h8l2 9H5z"),
        "sleep": stroke("Sleep", 2.2, "M20 14A8 8 0 1 1 10 4a6 6 0 0 0 10 10z"),
        // Not in the design source; drawn in the same 24-unit line style for the icon picked
        // from a habit's name (issue #134). The pencil is the fallback.
        "write": stroke("Pencil", 2.2, "M4 20l1-4L16 5l3 3L8 19z", "M14 7l3 3"),
        "water": stroke("Glass", 2.2, "M6 4h12l-1.5 16h-9z", "M6.5 9h11"),
        "gym": stroke("Dumbbell", 2.2, "M7 7v10M17 7v10M4 10v4M20 10v4M7 12h10"),
    ]

    /// "How Sprig works" (`A14-Onb-Ready`): the three rules' duotone icons, drawn in their own
    /// colours (no tint), each on a 40pt round tile.
    public static let Growth: ImageVector = duotone(
        "Growth", DaybreakColors.green,
        Duo("M12 21v-9"),
        Duo("M12 12c-1-4-4-6-8-5.5.5 4 3.5 6 8 5.5z", fill: Color(argb: 0xFFBD_E8CC)),
        Duo("M12 15c1-3.5 4-5 7.5-4-.5 3.5-3.5 5-7.5 4z", fill: Color(argb: 0xFFBD_E8CC))
    )

    /// A padlock opening: `<rect x=5 y=10 w=14 h=10 rx=2.5>` and the shackle.
    public static let Padlock: ImageVector = duotone(
        "Padlock", DaybreakColors.purple,
        Duo("M7.5 10h9a2.5 2.5 0 0 1 2.5 2.5v5a2.5 2.5 0 0 1-2.5 2.5h-9A2.5 2.5 0 0 1 5 17.5v-5A2.5 2.5 0 0 1 7.5 10z", fill: Color(argb: 0xFFCF_C8FF)),
        Duo("M8 10V7.5a4 4 0 0 1 7.5-2")
    )

    public static let ShieldDuo: ImageVector = duotone(
        "ShieldDuo", DaybreakColors.shieldBlue,
        Duo("M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z", fill: Color(argb: 0xFFC7_DCF6))
    )

    /// Break the lock, "What it costs" (`A4-Break`): duotone icons, a coloured line over a pale fill,
    /// drawn in their own colours (use them with no tint). Each sits in a 40pt round tile of
    /// `BreakTile`'s colour.
    public static let Wilt: ImageVector = duotone(
        "Wilt", Color(argb: 0xFFB2_3A3A),
        Duo("M12 21v-8"),
        Duo("M12 13c-1-3-3.5-4.5-7-4 .3 3.6 3 5.6 7 4z", fill: Color(argb: 0xFFF3_B7B7)),
        Duo("M12 16c1.5-2.6 4-3.3 6.5-2.4-1 2.8-3.6 3.8-6.5 2.4z", fill: Color(argb: 0xFFF3_B7B7)),
        Duo("M8 21h8")
    )

    /// Streak stays: a flame with a hot core.
    public static let StreakFlame: ImageVector = duotone(
        "StreakFlame", Color(argb: 0xFFC2_6A00),
        Duo("M12 3c.8 3.8 5 5.6 5 10.5a5 5 0 0 1-10 0c0-2.2 1-3.6 2.4-4.6.1 2 .9 3.1 2 3.1 0-3.4-.4-5.8.6-9z", fill: Color(argb: 0xFFFF_D38A)),
        Duo("M12 13.5c.6 1.6 2.2 2.2 2.2 3.8a2.2 2.2 0 0 1-4.4 0c0-1 .6-1.6 1.2-2 .1.8.5 1.2 1 1.2 0-1.1-.3-2 0-3z", fill: Color(argb: 0xFFFF_9F2E), stroked: false)
    )

    /// Breaks left: a ticket with a perforation. The design's `stroke-dasharray="1.6 2.2"` on
    /// `M14.5 7v10` is drawn as its three dashes, as the Android vector draws it.
    public static let Ticket: ImageVector = duotone(
        "Ticket", DaybreakColors.purple,
        Duo("M4 7.5A1.5 1.5 0 0 1 5.5 6h13A1.5 1.5 0 0 1 20 7.5V10a2 2 0 0 0 0 4v2.5a1.5 1.5 0 0 1-1.5 1.5h-13A1.5 1.5 0 0 1 4 16.5V14a2 2 0 0 0 0-4z", fill: Color(argb: 0xFFCF_C8FF)),
        Duo("M14.5 7v1.6M14.5 10.8v1.6M14.5 14.6v1.6")
    )

    /// The round tile behind each cost icon.
    public enum BreakTile {
        public static let wilt = Color(argb: 0xFFFB_E6E6)
        public static let streak = DaybreakColors.amberTint
        public static let breaks = DaybreakColors.purpleTint
    }

    /// One `<path>` of a duotone icon: filled with `fill` if set, outlined in the icon's colour if `stroked`.
    private struct Duo {
        let d: String
        let fill: Color?
        let stroked: Bool

        init(_ d: String, fill: Color? = nil, stroked: Bool = true) {
            self.d = d
            self.fill = fill
            self.stroked = stroked
        }
    }

    /// A duotone icon at the design's 1.8 stroke width, round caps and joins.
    private static func duotone(_ name: String, _ line: Color, _ parts: Duo...) -> ImageVector {
        ImageVector(name: name, parts: parts.map { p in
            ImageVector.Part(
                p.d,
                fill: p.fill.map { .color($0) },
                stroke: p.stroked ? .color(line) : nil,
                strokeLineWidth: 1.8,
                strokeLineCap: .round,
                strokeLineJoin: .round
            )
        })
    }

    /// An SVG `<circle>` as path data: two half-circle arcs.
    private static func circle(_ cx: Double, _ cy: Double, _ r: Double) -> String {
        "M\(cx - r) \(cy)a\(r) \(r) 0 1 0 \(2 * r) 0a\(r) \(r) 0 1 0 \(-2 * r) 0z"
    }

    private static func stroke(_ name: String, _ width: Double, _ paths: String...) -> ImageVector {
        ImageVector(name: name, parts: paths.map { d in
            ImageVector.Part(d, stroke: .content, strokeLineWidth: width, strokeLineCap: .round, strokeLineJoin: .round)
        })
    }
}
