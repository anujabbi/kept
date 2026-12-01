import Network

enum Connectivity {
    /// Whether the phone has a route to the internet right now. Decides how a failed or closed
    /// account sheet reads (`IdTokenResult.whenFailed`, `whenCancelled`); online when it cannot be told.
    static func isOnline() async -> Bool {
        for await path in NWPathMonitor() { return path.status == .satisfied }
        return true
    }
}
