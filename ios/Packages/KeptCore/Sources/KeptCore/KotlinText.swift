// String operations with the meaning of the Kotlin functions the Android domain code calls, where
// the Swift standard library's differ in the details: what counts as white space, and that Kotlin
// works on UTF-16 units one at a time. The ported files use these so their strings match
// Android's. Not part of the public API.
enum KotlinText {
    static let space: Unicode.Scalar = " "
    static let nbsp: Unicode.Scalar = "\u{00A0}"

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

    /// `String.replace(old, new)` for single characters.
    static func replace(_ text: String, _ old: Unicode.Scalar, _ new: Unicode.Scalar) -> String {
        var out = String.UnicodeScalarView()
        for scalar in text.unicodeScalars { out.append(scalar == old ? new : scalar) }
        return String(out)
    }

    /// `String.replace(' ', ' ')`: every space becomes a no-break space.
    static func noBreak(_ text: String) -> String { replace(text, space, nbsp) }

    /// `String.take(n)`: the first `n` UTF-16 units. A character outside the Basic Multilingual
    /// Plane is two units; it is kept whole or dropped, never cut in half.
    static func take(_ text: String, _ n: Int) -> String {
        var out = String.UnicodeScalarView()
        var units = 0
        for scalar in text.unicodeScalars {
            units += scalar.utf16.count
            if units > n { break }
            out.append(scalar)
        }
        return String(out)
    }

    /// `String.split('\n')`: empty pieces are kept.
    static func lines(_ text: String) -> [String] {
        text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map { String($0) }
    }

    /// `toString().padStart(2, '0')` for a number.
    static func twoDigits(_ n: Int) -> String {
        let digits = String(n)
        return String(repeating: "0", count: max(0, 2 - digits.count)) + digits
    }

    /// `getOrNull(1)?.isUpperCase() == true`: the second UTF-16 unit is an upper-case letter. Half
    /// of a surrogate pair has no case.
    static func secondCharIsUpperCase(_ text: String) -> Bool {
        let units = text.utf16
        guard units.count > 1, let scalar = Unicode.Scalar(units[units.index(after: units.startIndex)]) else { return false }
        return scalar.properties.isUppercase
    }

    /// `replaceFirstChar { it.lowercase() }`. A first character outside the Basic Multilingual
    /// Plane is left as it is, as Kotlin leaves a surrogate.
    static func lowercaseFirstChar(_ text: String) -> String {
        guard let first = text.unicodeScalars.first, first.value <= 0xFFFF else { return text }
        return first.properties.lowercaseMapping + String(text.unicodeScalars.dropFirst())
    }

    /// `replaceFirstChar { it.uppercaseChar() }`: the upper case that is one character, so "ß"
    /// stays "ß" rather than becoming "SS".
    static func uppercaseFirstChar(_ text: String) -> String {
        guard let first = text.unicodeScalars.first, first.value <= 0xFFFF,
              let upper = Unicode.Scalar(simpleUpper(UInt16(first.value))) else { return text }
        var out = String.UnicodeScalarView()
        out.append(upper)
        out.append(contentsOf: text.unicodeScalars.dropFirst())
        return String(out)
    }

    /// `equals(other, ignoreCase = true)`: the same length in UTF-16 units, and each pair of units
    /// equal as it is, in upper case, or in lower case.
    static func equalsIgnoreCase(_ a: String, _ b: String) -> Bool {
        let x = Array(a.utf16), y = Array(b.utf16)
        guard x.count == y.count else { return false }
        return zip(x, y).allSatisfy { p, q in
            if p == q { return true }
            let up = simpleUpper(p), uq = simpleUpper(q)
            return up == uq || simpleLower(up) == simpleLower(uq)
        }
    }

    /// `Character.toUpperCase(char)` for a UTF-16 unit: the one-character mapping, or the unit itself.
    /// Where the full upper case is two characters, the one-character form is the title case if
    /// that is a single character (Greek "ᾳ" → "ᾼ"), and otherwise there is none ("ß").
    private static func simpleUpper(_ unit: UInt16) -> UInt16 {
        guard let scalar = Unicode.Scalar(unit) else { return unit }
        return single(scalar.properties.uppercaseMapping) ?? single(scalar.properties.titlecaseMapping) ?? unit
    }

    /// `Character.toLowerCase(char)` for a UTF-16 unit.
    private static func simpleLower(_ unit: UInt16) -> UInt16 {
        // "İ" lowers to "i" as one character; its full mapping adds a combining dot.
        if unit == 0x0130 { return 0x0069 }
        guard let scalar = Unicode.Scalar(unit) else { return unit }
        return single(scalar.properties.lowercaseMapping) ?? unit
    }

    /// The mapping when it is exactly one character of the Basic Multilingual Plane.
    private static func single(_ mapped: String) -> UInt16? {
        let scalars = mapped.unicodeScalars
        guard scalars.count == 1, let only = scalars.first, only.value <= 0xFFFF else { return nil }
        return UInt16(only.value)
    }
}
