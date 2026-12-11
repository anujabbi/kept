// Port of core/data/RestoreGate.kt, turned round for iPhone.

import Foundation

/// Tells whether KEPT's data on this iPhone came back from a backup and the person has not yet
/// chosen what to do with it (#319).
///
/// Android is told when a restore finishes and leaves a note saying so. An iPhone is never told:
/// an iCloud or computer backup, or a transfer from the old iPhone, puts the store back before
/// KEPT first runs and says nothing. So the note is turned round. Every install leaves a mark, a
/// file the system keeps out of every backup, and writes into the store that it did. A store that
/// says it was marked, on an install with no mark, can only have come from a backup.
///
/// A store no marking build has opened yet (a new install, or an update from a build before
/// this one) says nothing, so it is adopted, never asked about: an update is not a restore.
public struct RestoreGate: Sendable {
    /// The mark's name, in the App Group container beside the store.
    public static let file = "install-mark"

    private let mark: URL?
    private let prefs: KeptPreferences

    /// `directory` is where the mark is kept: the App Group container. Without one (a preview, a
    /// test, a build not provisioned for the group) nothing is ever pending.
    public init(directory: URL?, prefs: KeptPreferences) {
        mark = directory?.appendingPathComponent(Self.file)
        self.prefs = prefs
    }

    /// The store came from a backup and the question is still open. A store that cannot be read
    /// is not pending: nothing should be asked about data that cannot be shown.
    public func isPending() async -> Bool {
        guard let mark, !FileManager.default.fileExists(atPath: mark.path) else { return false }
        return (try? await prefs.installMarked()) == true
    }

    /// Launch, before anything is decided: a store that no marking build has opened is this
    /// install's own, so it gets the mark. A store that says it was marked is left alone: with
    /// the mark it is settled, without it the question is pending.
    public func adoptIfUnmarked() async {
        guard mark != nil, (try? await prefs.installMarked()) == false else { return }
        await clear()
    }

    /// The person chose, or there was nothing to ask about: the data is this install's from now
    /// on. The mark is written before the store says so; the other way round, a crash between
    /// the two would look like a restore on the next launch.
    public func clear() async {
        guard let mark else { return }
        do {
            try FileManager.default.createDirectory(at: mark.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: mark.path) { try Data().write(to: mark) }
            // What keeps the mark behind when the store travels: without it the mark would be
            // restored too, and nothing would ever be pending.
            var excluded = URLResourceValues()
            excluded.isExcludedFromBackup = true
            var url = mark
            try url.setResourceValues(excluded)
            try await prefs.setInstallMarked()
        } catch {
            // The mark could not be written (no space, or the store is suspended). The question,
            // if there was one, is asked again next time, and never comes up for an unmarked store.
        }
    }
}
