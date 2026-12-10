// Port of core/data/LocalDataWiper.kt.

import Foundation

/// "Start fresh" after a restore (#319): deletes everything the backup brought back, so the phone
/// is as a new install. Every table (habits, check-ins, days, gallery, weekly goals), the proof
/// photos, a restored sign-in (on the phone only, no server call), then the preferences (streak,
/// Sprig, onboarding, the exceptions). The caller clears the `RestoreGate` after this returns, so
/// a crash part way asks again rather than leaving half the data.
public struct LocalDataWiper: Sendable {
    private let database: KeptDatabase
    private let prefs: KeptPreferences
    private let proofDirectory: URL?
    private let clearAccount: @Sendable () async -> Void

    /// `proofDirectory` is where `ProofFiles` keeps proof photos, or nil when there is no shared
    /// container. `clearAccount` is `AccountRepository.clearOnPhone`; this package does not know
    /// the account layer.
    public init(database: KeptDatabase, prefs: KeptPreferences, proofDirectory: URL?, clearAccount: @escaping @Sendable () async -> Void) {
        self.database = database
        self.prefs = prefs
        self.proofDirectory = proofDirectory
        self.clearAccount = clearAccount
    }

    public func wipe() async throws {
        try await database.clearAllTables()
        if let proofDirectory, FileManager.default.fileExists(atPath: proofDirectory.path) {
            try FileManager.default.removeItem(at: proofDirectory)
        }
        await clearAccount()
        try await prefs.clearAll()
    }
}
