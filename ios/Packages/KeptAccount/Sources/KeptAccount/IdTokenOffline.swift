// Port of the companion object of core/data/account/CredentialManagerGoogleIdTokenSource.kt.
// The sheets themselves are in KeptAccountSupabase; these two rules are here so they run in tests.

extension IdTokenResult {
    /// A sheet's failure while offline is a connection failure, whatever its type.
    public static func whenFailed(online: Bool, cause: any Error) -> IdTokenResult {
        .failed(cause: online ? cause : ConnectionFailure(message: "No internet while signing in", cause: cause))
    }

    /// A sheet that cannot reach its server is closed by the person, which reads as a cancel (on
    /// Android, Play services itself reports the network error as one). Offline, a cancel is
    /// therefore read as a failure, so the person sees the connection line rather than
    /// "Sign-in cancelled."
    public static func whenCancelled(_ online: Bool) -> IdTokenResult {
        online ? .cancelled : .failed(cause: ConnectionFailure(message: "No internet while the account sheet was open"))
    }
}
