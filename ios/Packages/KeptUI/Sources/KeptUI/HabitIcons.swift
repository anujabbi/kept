// Port of core/ui/HabitIcons.kt.

import KeptCore
import SwiftUI

public enum HabitIcons {
    public static let all: [(String, ImageVector)] = [
        ("run", MaterialOutlined.DirectionsRun),
        ("book", MaterialOutlined.MenuBook),
        ("sleep", MaterialOutlined.Bedtime),
        ("music", MaterialOutlined.MusicNote),
        ("study", MaterialOutlined.School),
        ("tidy", MaterialOutlined.CleaningServices),
        ("water", MaterialOutlined.LocalDrink),
        ("gym", MaterialOutlined.FitnessCenter),
        ("calm", MaterialOutlined.SelfImprovement),
        ("art", MaterialOutlined.Brush),
        ("write", MaterialOutlined.Edit),
        ("star", MaterialOutlined.Star),
    ]

    public static func of(_ key: String) -> ImageVector { all.first { $0.0 == key }?.1 ?? MaterialOutlined.Star }

    /// The Daybreak line icon for `key` where the design draws one, else the icon above.
    public static func daybreak(_ key: String) -> ImageVector { DaybreakIcons.habit(key) ?? of(key) }
}

/// The twelve Material "Outlined" icons the Android app takes from `androidx.compose.material.icons`,
/// with the path data of that library (material-icons 1.7.6): filled shapes on a 24-unit view box.
private enum MaterialOutlined {
    static let DirectionsRun = filled("Outlined.DirectionsRun", "M13.49 5.48c1.1 0 2 -0.9 2 -2s-0.9 -2 -2 -2s-2 0.9 -2 2s0.9 2 2 2ZM9.89 19.38l1 -4.4l2.1 2v6h2v-7.5l-2.1 -2l0.6 -3c1.3 1.5 3.3 2.5 5.5 2.5v-2c-1.9 0 -3.5 -1 -4.3 -2.4l-1 -1.6c-0.4 -0.6 -1 -1 -1.7 -1c-0.3 0 -0.5 0.1 -0.8 0.1l-5.2 2.2v4.7h2v-3.4l1.8 -0.7l-1.6 8.1l-4.9 -1l-0.4 2l7 1.4Z")
    static let MenuBook = filled(
        "Outlined.MenuBook",
        "M21 5c-1.11 -0.35 -2.33 -0.5 -3.5 -0.5c-1.95 0 -4.05 0.4 -5.5 1.5c-1.45 -1.1 -3.55 -1.5 -5.5 -1.5S2.45 4.9 1 6v14.65c0 0.25 0.25 0.5 0.5 0.5c0.1 0 0.15 -0.05 0.25 -0.05C3.1 20.45 5.05 20 6.5 20c1.95 0 4.05 0.4 5.5 1.5c1.35 -0.85 3.8 -1.5 5.5 -1.5c1.65 0 3.35 0.3 4.75 1.05c0.1 0.05 0.15 0.05 0.25 0.05c0.25 0 0.5 -0.25 0.5 -0.5V6C22.4 5.55 21.75 5.25 21 5ZM21 18.5c-1.1 -0.35 -2.3 -0.5 -3.5 -0.5c-1.7 0 -4.15 0.65 -5.5 1.5V8c1.35 -0.85 3.8 -1.5 5.5 -1.5c1.2 0 2.4 0.15 3.5 0.5V18.5Z",
        "M17.5 10.5c0.88 0 1.73 0.09 2.5 0.26V9.24C19.21 9.09 18.36 9 17.5 9c-1.7 0 -3.24 0.29 -4.5 0.83v1.66C14.13 10.85 15.7 10.5 17.5 10.5Z",
        "M13 12.49v1.66c1.13 -0.64 2.7 -0.99 4.5 -0.99c0.88 0 1.73 0.09 2.5 0.26V11.9c-0.79 -0.15 -1.64 -0.24 -2.5 -0.24C15.8 11.66 14.26 11.96 13 12.49Z",
        "M17.5 14.33c-1.7 0 -3.24 0.29 -4.5 0.83v1.66c1.13 -0.64 2.7 -0.99 4.5 -0.99c0.88 0 1.73 0.09 2.5 0.26v-1.52C19.21 14.41 18.36 14.33 17.5 14.33Z"
    )
    static let Bedtime = filled("Outlined.Bedtime", "M9.27 4.49c-1.63 7.54 3.75 12.41 7.66 13.8C15.54 19.38 13.81 20 12 20c-4.41 0 -8 -3.59 -8 -8C4 8.55 6.2 5.6 9.27 4.49M11.99 2.01C6.4 2.01 2 6.54 2 12c0 5.52 4.48 10 10 10c3.71 0 6.93 -2.02 8.66 -5.02c-7.51 -0.25 -12.09 -8.43 -8.32 -14.97C12.22 2.01 12.11 2.01 11.99 2.01L11.99 2.01Z")
    static let MusicNote = filled("Outlined.MusicNote", "M12 3l0.01 10.55c-0.59 -0.34 -1.27 -0.55 -2 -0.55C7.79 13 6 14.79 6 17s1.79 4 4.01 4S14 19.21 14 17L14 7h4L18 3h-6ZM10.01 19c-1.1 0 -2 -0.9 -2 -2s0.9 -2 2 -2s2 0.9 2 2s-0.9 2 -2 2Z")
    static let School = filled("Outlined.School", "M12 3L1 9l4 2.18v6L12 21l7 -3.82v-6l2 -1.09L21 17h2L23 9L12 3ZM18.82 9L12 12.72L5.18 9L12 5.28L18.82 9ZM17 15.99l-5 2.73l-5 -2.73v-3.72L12 15l5 -2.73v3.72Z")
    static let CleaningServices = filled("Outlined.CleaningServices", "M16 11h-1V3c0 -1.1 -0.9 -2 -2 -2h-2C9.9 1 9 1.9 9 3v8H8c-2.76 0 -5 2.24 -5 5v7h18v-7C21 13.24 18.76 11 16 11ZM11 3h2v8h-2V3ZM19 21h-2v-3c0 -0.55 -0.45 -1 -1 -1s-1 0.45 -1 1v3h-2v-3c0 -0.55 -0.45 -1 -1 -1s-1 0.45 -1 1v3H9v-3c0 -0.55 -0.45 -1 -1 -1s-1 0.45 -1 1v3H5v-5c0 -1.65 1.35 -3 3 -3h8c1.65 0 3 1.35 3 3V21Z")
    static let LocalDrink = filled("Outlined.LocalDrink", "M3 2l2.01 18.23C5.13 21.23 5.97 22 7 22h10c1.03 0 1.87 -0.77 1.99 -1.77L21 2L3 2ZM17 20l-10 0.01L5.89 10L18.1 10L17 20ZM18.33 8L5.67 8l-0.44 -4h13.53l-0.43 4ZM12 19c1.66 0 3 -1.34 3 -3c0 -2 -3 -5.4 -3 -5.4S9 14 9 16c0 1.66 1.34 3 3 3ZM12 13.91c0.59 0.91 1 1.73 1 2.09c0 0.55 -0.45 1 -1 1s-1 -0.45 -1 -1c0 -0.37 0.41 -1.19 1 -2.09Z")
    static let FitnessCenter = filled("Outlined.FitnessCenter", "M20.57 14.86L22 13.43L20.57 12L17 15.57L8.43 7L12 3.43L10.57 2L9.14 3.43L7.71 2L5.57 4.14L4.14 2.71L2.71 4.14l1.43 1.43L2 7.71l1.43 1.43L2 10.57L3.43 12L7 8.43L15.57 17L12 20.57L13.43 22l1.43 -1.43L16.29 22l2.14 -2.14l1.43 1.43l1.43 -1.43l-1.43 -1.43L22 16.29l-1.43 -1.43Z")
    static let SelfImprovement = filled(
        "Outlined.SelfImprovement",
        "M12 6m-2 0a2 2 0 1 1 4 0a2 2 0 1 1 -4 0",
        "M21 16v-2c-2.24 0 -4.16 -0.96 -5.6 -2.68l-1.34 -1.6C13.68 9.26 13.12 9 12.53 9h-1.05c-0.59 0 -1.15 0.26 -1.53 0.72l-1.34 1.6C7.16 13.04 5.24 14 3 14v2c2.77 0 5.19 -1.17 7 -3.25V15l-3.88 1.55C5.45 16.82 5 17.48 5 18.21C5 19.2 5.8 20 6.79 20H9v-0.5c0 -1.38 1.12 -2.5 2.5 -2.5h3c0.28 0 0.5 0.22 0.5 0.5S14.78 18 14.5 18h-3c-0.83 0 -1.5 0.67 -1.5 1.5V20h7.21C18.2 20 19 19.2 19 18.21c0 -0.73 -0.45 -1.39 -1.12 -1.66L14 15v-2.25C15.81 14.83 18.23 16 21 16Z"
    )
    static let Brush = filled("Outlined.Brush", "M7 16c0.55 0 1 0.45 1 1c0 1.1 -0.9 2 -2 2c-0.17 0 -0.33 -0.02 -0.5 -0.05c0.31 -0.55 0.5 -1.21 0.5 -1.95c0 -0.55 0.45 -1 1 -1M18.67 3c-0.26 0 -0.51 0.1 -0.71 0.29L9 12.25L11.75 15l8.96 -8.96c0.39 -0.39 0.39 -1.02 0 -1.41l-1.34 -1.34c-0.2 -0.2 -0.45 -0.29 -0.7 -0.29ZM7 14c-1.66 0 -3 1.34 -3 3c0 1.31 -1.16 2 -2 2c0.92 1.22 2.49 2 4 2c2.21 0 4 -1.79 4 -4c0 -1.66 -1.34 -3 -3 -3Z")
    static let Edit = filled("Outlined.Edit", "M14.06 9.02l0.92 0.92L5.92 19L5 19v-0.92l9.06 -9.06M17.66 3c-0.25 0 -0.51 0.1 -0.7 0.29l-1.83 1.83l3.75 3.75l1.83 -1.83c0.39 -0.39 0.39 -1.02 0 -1.41l-2.34 -2.34c-0.2 -0.2 -0.45 -0.29 -0.71 -0.29ZM14.06 6.19L3 17.25L3 21h3.75L17.81 9.94l-3.75 -3.75Z")
    static let Star = filled("Outlined.Star", "M12 17.27L18.18 21l-1.64 -7.03L22 9.24l-7.19 -0.61L12 2L9.19 8.63L2 9.24l5.46 4.73L5.82 21L12 17.27Z")

    private static func filled(_ name: String, _ paths: String...) -> ImageVector {
        ImageVector(name: name, parts: paths.map { ImageVector.Part($0, fill: .content) })
    }
}

public struct HabitTemplate: Equatable, Sendable {
    public let title: String
    public let iconKey: String
    public let proofType: ProofType
    public let targetValue: Int
    public let unit: String

    public init(title: String, iconKey: String, proofType: ProofType, targetValue: Int, unit: String) {
        self.title = title
        self.iconKey = iconKey
        self.proofType = proofType
        self.targetValue = targetValue
        self.unit = unit
    }

    public var subtitle: String {
        switch proofType {
        case .manual: targetValue > 1 ? "\(targetValue) \(unit)" : unit
        case .photo: "photo proof"
        }
    }
}

public enum HabitTemplates {
    public static let list = [
        HabitTemplate(title: "Exercise", iconKey: "run", proofType: .manual, targetValue: 30, unit: "min"),
        HabitTemplate(title: "Read", iconKey: "book", proofType: .manual, targetValue: 10, unit: "pages"),
        HabitTemplate(title: "Practice", iconKey: "music", proofType: .manual, targetValue: 20, unit: "min"),
        HabitTemplate(title: "Study", iconKey: "study", proofType: .manual, targetValue: 45, unit: "min"),
        HabitTemplate(title: "Tidy room", iconKey: "tidy", proofType: .photo, targetValue: 1, unit: "photo"),
    ]
}
