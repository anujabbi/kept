/// The Supabase calls the account layer makes, and no others: what supabase-kt's `SupabaseClient`
/// is to `SupabaseAccountRepository` on Android. The real one is `SupabaseClients.create` in
/// KeptAccountSupabase; tests fake it, so the repository runs with no network and no SDK.
///
/// Nothing here reads or writes a table, and `rpc` takes a function name and no arguments, so no
/// habit data can be sent through it (#193, item 7).
public protocol SupabaseAccountClient: Sendable {
    /// The stored session as it is now.
    var sessionStatus: SessionStatus { get }

    /// `sessionStatus`, then every change to it, for as long as the stream is read.
    func sessionStatusChanges() -> AsyncStream<SessionStatus>

    /// Exchanges a provider's ID token for a session, which is then stored and restored on the
    /// next start. `nonce` is the raw value whose SHA-256 the provider signed into the token.
    @discardableResult
    func signInWithIdToken(provider: IdTokenProvider, idToken: String, nonce: String) async throws -> SessionUser

    /// Ends this phone's session on the server, then on the phone.
    func signOut() async throws

    /// Removes the session from the phone and tells the server nothing.
    func clearSession() async throws

    /// Calls a server function with no arguments, as the signed-in user.
    func rpc(_ function: String) async throws

    /// Stores a name in the signed-in user's metadata, under `full_name`.
    func updateUser(fullName: String) async throws
}

/// Who issued an ID token.
public enum IdTokenProvider: String, CaseIterable, Sendable {
    case google
    case apple
}

/// Where the stored session is: supabase-kt's `SessionStatus`, which `SupabaseAccountRepository.accountOf` reads.
public enum SessionStatus: Equatable, Sendable {
    /// The stored session has not been read yet.
    case initializing
    case authenticated(SessionUser)
    case notAuthenticated
    /// A session is stored, but its access token has expired and has not been refreshed: offline
    /// at start, say. The session is kept.
    case refreshFailure
}

/// The part of a session's user the account layer shows.
public struct SessionUser: Equatable, Sendable {
    public let email: String?
    /// The user's metadata, primitives only, each as its text.
    public let userMetadata: [String: String]

    public init(email: String?, userMetadata: [String: String] = [:]) {
        self.email = email
        self.userMetadata = userMetadata
    }
}
