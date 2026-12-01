import Foundation

enum AppleName {
    /// The name Apple hands over with a first sign-in as one line: the given and family names
    /// with a space between them, or nil when Apple gave neither.
    static func full(_ name: PersonNameComponents?) -> String? {
        let parts = [name?.givenName, name?.familyName].compactMap { $0 }.filter { !$0.allSatisfy(\.isWhitespace) }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}
