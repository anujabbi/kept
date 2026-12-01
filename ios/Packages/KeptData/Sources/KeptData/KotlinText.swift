// String operations with the meaning of the Kotlin functions the Android data layer calls, where
// the Swift standard library's differ in what counts as white space and in how length is counted.
// The same rules as `KotlinText` in KeptCore, which keeps its copy to itself.
enum KotlinText {
    /// `Char.isWhitespace()`: a Unicode space, line or paragraph separator, or one of the ASCII
    /// controls tab to carriage return and FS to US.
    static func isWhitespace(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .spaceSeparator, .lineSeparator, .paragraphSeparator:
            return true
        default:
            return (0x09...0x0D).contains(scalar.value) || (0x1C...0x1F).contains(scalar.value)
        }
    }

    /// `String.trim()`.
    static func trim(_ text: String) -> String {
        let scalars = text.unicodeScalars
        guard let first = scalars.firstIndex(where: { !isWhitespace($0) }),
              let last = scalars.lastIndex(where: { !isWhitespace($0) }) else { return "" }
        return String(scalars[first...last])
    }

    /// `String.isBlank()`: empty, or white space only.
    static func isBlank(_ text: String) -> Bool { text.unicodeScalars.allSatisfy(isWhitespace) }

    /// `String.length`: UTF-16 units, so a character outside the Basic Multilingual Plane is two.
    static func length(_ text: String) -> Int { text.utf16.count }
}
