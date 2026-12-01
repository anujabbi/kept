extension String {
    /// This text with every hyphen inside a word tied to the letter after it, so a line never ends
    /// between them: "your 12-day streak" wraps before "12-day", not after "12-".
    ///
    /// Android, with hyphenation off as KEPT has it, breaks lines only at spaces. Core Text also
    /// breaks after a hyphen. A word joiner (U+2060) after the hyphen takes that break away; it has
    /// no width and draws nothing. Pass the result to `KeptText`; the copy itself stays as written.
    var unbrokenAtHyphens: String {
        guard contains("-") else { return self }
        var out = ""
        out.reserveCapacity(count + 2)
        var previous: Character?
        var rest = self[...]
        while let character = rest.first {
            rest = rest.dropFirst()
            out.append(character)
            if character == "-", let before = previous, !before.isWhitespace, let after = rest.first, !after.isWhitespace {
                out.append("\u{2060}")
            }
            previous = character
        }
        return out
    }
}
