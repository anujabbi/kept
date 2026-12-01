// Where photo proofs are kept. On Android `newProofFile` (core/ui/PhotoProof.kt) writes
// `files/proof/proof_{ms}.jpg` and stores the absolute path.

import Foundation

/// The photo-proof folder in the App Group container. `HabitEntryEntity.photoPath` holds a path
/// relative to it (the file's name), never an absolute one: the container's own path is not
/// promised to stay the same from one install or restore to the next.
public enum ProofFiles {
    /// The folder's name inside the container, as on Android.
    public static let folder = "proof"

    /// The folder photo proofs are kept in, created if it is not there yet. Throws when the build
    /// is not provisioned for the App Group.
    public static func directory() throws -> URL {
        guard let container = AppGroup.containerURL else { throw KeptDatabase.OpenError.noSharedContainer }
        return try directory(in: container)
    }

    /// The same folder under another root, for tests and previews.
    public static func directory(in container: URL) throws -> URL {
        let url = container.appendingPathComponent(folder, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// The name of a new proof taken at `nowMillis`: "proof_1790000000000.jpg". This is what goes
    /// in `photoPath`.
    public static func newPath(nowMillis: Int) -> String {
        "proof_\(nowMillis).jpg"
    }
}
