#if os(iOS)
import FamilyControls
import Foundation
import KeptLockCore
import os

/// The exceptions to the lock: Apple's `FamilyActivitySelection`, and the opaque blob the data
/// layer stores it as (`Settings.exceptionsSelection`, with `Settings.exceptionsCount` beside it).
///
/// An iPhone app never learns which apps these are. The selection holds tokens that only the
/// system can turn into a name and an icon (`Label(token)`), or into an exception to the shield.
public enum ExceptionsSelection {
    /// Nothing picked. With `includeEntireCategory`, picking a whole category in Apple's picker
    /// also lists every app in it: the shield can only make exceptions of apps and sites, not of
    /// categories, so without the apps a picked category would stay locked.
    public static func empty() -> FamilyActivitySelection {
        FamilyActivitySelection(includeEntireCategory: true)
    }

    /// The stored selection, or `empty()` for nil or for bytes that cannot be read: a lock with
    /// no exceptions is the safe reading of a blob that will not decode.
    public static func decode(_ data: Data?) -> FamilyActivitySelection {
        guard let data else { return empty() }
        do {
            return try PropertyListDecoder().decode(FamilyActivitySelection.self, from: data)
        } catch {
            Logger(subsystem: "com.zenai.kept.ios", category: "lock")
                .error("the stored exceptions could not be read; locking with none: \(String(describing: error), privacy: .public)")
            return empty()
        }
    }

    /// The blob to store: a binary property list, or nil when nothing is picked.
    public static func encode(_ selection: FamilyActivitySelection) -> Data? {
        guard count(selection) > 0 else { return nil }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try? encoder.encode(selection)
    }

    /// How many things stay open: the apps and the sites. Categories are not counted, because a
    /// picked category is already there as its apps.
    public static func count(_ selection: FamilyActivitySelection) -> Int {
        selection.applicationTokens.count + selection.webDomainTokens.count
    }
}
#endif
