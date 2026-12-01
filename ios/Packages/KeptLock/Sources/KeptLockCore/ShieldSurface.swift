import Foundation
import KeptCore
import KeptData

/// The folder in the App Group container that the shield extensions read and write, so that
/// neither has to open the database:
///
/// | File | Written by | Read by |
/// |---|---|---|
/// | `face.json` | `LockEnforcer.refresh()` (the app and the monitor extension) | the shield configuration extension |
/// | `shield-sprig-guard.png`, `shield-sprig-sleep.png` | the app (`ShieldIconWriter`, KeptLockUI) | the shield configuration extension |
/// | `icon-state` | the app (`ShieldIconWriter`) | the app, to skip drawing again |
/// | `lock-shown.log` | the shield action extension, one line per "Open KEPT" | the app (`takeLockShown`) |
///
/// The files keep the container's default protection, like the database: readable from the first
/// unlock after a restart, which is what lets the monitor write with the phone locked.
public struct ShieldSurface: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// `Shield/` in the App Group container, or nil when the build is not provisioned for the group.
    public static var shared: ShieldSurface? {
        AppGroup.containerURL.map { ShieldSurface(directory: $0.appendingPathComponent("Shield", isDirectory: true)) }
    }

    // MARK: - What the shield says

    public var faceURL: URL { directory.appendingPathComponent("face.json") }

    /// Stores `face`. Does nothing when it is what the file already says, so a refresh that
    /// changes nothing writes nothing.
    public func writeFace(_ face: ShieldFace) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try write(try encoder.encode(face), to: faceURL)
    }

    /// The stored face, or nil when none was written or it cannot be read.
    public func readFace() -> ShieldFace? {
        guard let data = try? Data(contentsOf: faceURL) else { return nil }
        return try? JSONDecoder().decode(ShieldFace.self, from: data)
    }

    // MARK: - Sprig

    public func iconURL(_ icon: ShieldIcon) -> URL { directory.appendingPathComponent(icon.fileName) }

    /// What the stored icons were drawn from (`ShieldIconWriter` decides the wording).
    public var iconStateURL: URL { directory.appendingPathComponent("icon-state") }

    public func writeIcon(_ png: Data, _ icon: ShieldIcon) throws {
        try write(png, to: iconURL(icon))
    }

    public func readIconState() -> String? {
        (try? Data(contentsOf: iconStateURL)).flatMap { String(data: $0, encoding: .utf8) }
    }

    public func writeIconState(_ state: String) throws {
        try write(Data(state.utf8), to: iconStateURL)
    }

    // MARK: - "Open KEPT" presses

    public var lockShownURL: URL { directory.appendingPathComponent("lock-shown.log") }

    /// Notes one press of "Open KEPT" on the shield. Each press is one appended line, the moment
    /// it happened in epoch milliseconds: an append is atomic, so a press made while the app is
    /// taking the count is in one batch or the next, never lost.
    public func bumpLockShown(at now: Instant = Instant(Date())) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let descriptor = open(lockShownURL.path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        guard descriptor >= 0 else { return }
        defer { close(descriptor) }
        let line = Array("\(now.toEpochMilli())\n".utf8)
        _ = line.withUnsafeBytes { Darwin.write(descriptor, $0.baseAddress, $0.count) }
    }

    /// The presses since the last call, oldest first, and forgets them. The app reports each as a
    /// `lock_shown` event.
    public func takeLockShown() -> [Instant] {
        // Moved aside first, so a press that lands meanwhile starts the next file.
        let taken = directory.appendingPathComponent("lock-shown.\(UUID().uuidString).taken")
        guard (try? FileManager.default.moveItem(at: lockShownURL, to: taken)) != nil else { return [] }
        defer { try? FileManager.default.removeItem(at: taken) }
        guard let text = (try? Data(contentsOf: taken)).flatMap({ String(data: $0, encoding: .utf8) }) else { return [] }
        return text.split(separator: "\n").compactMap { Int($0) }.map(Instant.ofEpochMilli)
    }

    // MARK: -

    /// Replaces the file in one step, and only when its contents would change.
    private func write(_ data: Data, to url: URL) throws {
        if (try? Data(contentsOf: url)) == data { return }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}
