import SwiftUI

extension Color {
    /// A colour from a 0xRRGGBB literal, as the Android tokens are written.
    public init(rgb: UInt32) {
        self.init(
            .sRGB,
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }
}

/// Daybreak colour tokens (`core/ui/Tokens.kt`). Only the few the app shell needs so far; the rest
/// arrive with the KeptUI foundation.
public enum DaybreakColors {
    public static let ink = Color(rgb: 0x1E1B3C)
    public static let cream = Color(rgb: 0xFFF9F1)
}

public enum Sky {
    public static let dawn = Color(rgb: 0xFFD0A6)
}
