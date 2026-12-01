import Foundation
import KeptAccountTestSupport

@testable import KeptAccount

/// One call that would leave the phone, as the Kotlin tests' mock engine records requests.
enum Sent: Equatable, Sendable {
    /// `POST /auth/v1/token?grant_type=id_token`
    case token(provider: IdTokenProvider, idToken: String, nonce: String)
    /// `POST /auth/v1/logout`
    case logout
    /// `PUT /auth/v1/user`
    case user(fullName: String)
    /// `POST /rest/v1/rpc/<function>`, with the access token of the session stored when it was made.
    case rpc(function: String, bearer: String?)

    /// Whether the call goes to the auth server (`/auth/v1/`).
    var isAuth: Bool {
        if case .rpc = self { false } else { true }
    }

    /// Everything the call carries.
    var body: String {
        switch self {
        case .token(let provider, let idToken, let nonce): "id_token=\(idToken) nonce=\(nonce) provider=\(provider.rawValue)"
        case .logout: ""
        case .user(let fullName): "full_name=\(fullName)"
        case .rpc: "{}"
        }
    }
}

/// The session a phone has stored: what supabase-kt's `MemorySessionManager` is to the Kotlin tests.
final class MemorySessionManager: Sendable {
    struct Session: Equatable, Sendable {
        var accessToken: String
        var user: SessionUser
    }

    private let session: Box<Session?>

    init(_ session: Session? = nil) {
        self.session = Box(session)
    }

    func loadSession() -> Session? { session.value }
    func saveSession(_ session: Session) { self.session.value = session }
    func deleteSession() { session.value = nil }
}

/// How the server answers, as the Kotlin tests' `engine(fail, status, rpc)`. `fail` and `status`
/// answer the auth calls. `rpc` answers `delete_my_account` (#195): it is given how many times
/// the RPC was called before this one, and returns a status or throws.
struct Engine: Sendable {
    var fail: (any Error)? = nil
    var status: Int = 200
    var rpc: @Sendable (Int) throws -> Int = { _ in 204 }
    /// Who the server says signed in with Apple. Apple's ID token carries the email and no name,
    /// so a name is there only when the account already had one.
    var appleUser: SessionUser = Fixtures.samFromApple
    /// The status of the call that stores a name, when it should differ from `status`.
    var userStatus: Int? = nil
}

/// A status the server answered with that is not a success.
struct ServerError: Error, Equatable {
    let status: Int
}

/// `SupabaseAccountClient` with the server and the stored session faked. It behaves as supabase-kt
/// does: the stored session is read a moment after the start, and a `signOut` the server did not
/// answer throws and leaves the session stored.
final class FakeSupabase: SupabaseAccountClient {
    private let engine: Engine
    private let sessions: MemorySessionManager
    private let sent: Box<[Sent]>
    private let status = MutableStateFlow(SessionStatus.initializing)

    init(engine: Engine, sessions: MemorySessionManager, sent: Box<[Sent]>) {
        self.engine = engine
        self.sessions = sessions
        self.sent = sent
        Task { [status, sessions] in status.value = Self.status(of: sessions) }
    }

    private static func status(of sessions: MemorySessionManager) -> SessionStatus {
        sessions.loadSession().map { .authenticated($0.user) } ?? .notAuthenticated
    }

    private func readStatus() {
        status.value = Self.status(of: sessions)
    }

    var sessionStatus: SessionStatus { status.value }

    func sessionStatusChanges() -> AsyncStream<SessionStatus> { status.stream() }

    /// The auth server's answer: the failure, the refusal, or nothing wrong.
    private func answer() throws {
        if let fail = engine.fail { throw fail }
        if engine.status != 200 { throw ServerError(status: engine.status) }
    }

    func signInWithIdToken(provider: IdTokenProvider, idToken: String, nonce: String) async throws -> SessionUser {
        sent.update { $0.append(.token(provider: provider, idToken: idToken, nonce: nonce)) }
        try answer()
        let user = provider == .google ? Fixtures.sam : engine.appleUser
        sessions.saveSession(.init(accessToken: "access-1", user: user))
        readStatus()
        return user
    }

    func signOut() async throws {
        if sessions.loadSession() != nil {
            sent.update { $0.append(.logout) }
            try answer()
        }
        sessions.deleteSession()
        readStatus()
    }

    func clearSession() async throws {
        sessions.deleteSession()
        readStatus()
    }

    func rpc(_ function: String) async throws {
        let before = sent.update { sent in
            let before = sent.count { if case .rpc = $0 { true } else { false } }
            sent.append(.rpc(function: function, bearer: self.sessions.loadSession()?.accessToken))
            return before
        }
        let code = try engine.rpc(before)
        if code >= 300 { throw ServerError(status: code) }
    }

    func updateUser(fullName: String) async throws {
        sent.update { $0.append(.user(fullName: fullName)) }
        try answer()
        if let userStatus = engine.userStatus, userStatus != 200 { throw ServerError(status: userStatus) }
        guard var session = sessions.loadSession() else { throw ServerError(status: 401) }
        session.user = SessionUser(email: session.user.email, userMetadata: session.user.userMetadata.merging(["full_name": fullName]) { $1 })
        sessions.saveSession(session)
        readStatus()
    }
}

enum Fixtures {
    /// The user in the Kotlin tests' `sessionJson`.
    static let sam = SessionUser(email: "sam@example.com", userMetadata: ["full_name": "Sam Rivera", "email": "sam@example.com"])
    /// The same person as Apple's ID token describes them: no name.
    static let samFromApple = SessionUser(email: "sam@example.com", userMetadata: ["email": "sam@example.com"])

    /// The Kotlin tests' `stored()`: the session a signed-in phone starts with.
    static func stored() -> MemorySessionManager.Session {
        .init(accessToken: "access-1", user: sam)
    }
}

/// The repository the Kotlin tests' `repo(...)` builds: a client over `engine` and `sessions`
/// that records into `sent`, and a fixed nonce. A blank key gives no client, as
/// `SupabaseClients.create` does (checked against the real one in SupabaseClientsTests).
func makeRepo(
    sent: Box<[Sent]>,
    tokens: any GoogleIdTokenSource,
    appleTokens: any AppleIdTokenSource,
    engine: Engine,
    sessions: MemorySessionManager,
    key: String
) -> SupabaseAccountRepository {
    SupabaseAccountRepository(
        client: key.isEmpty ? nil : FakeSupabase(engine: engine, sessions: sessions, sent: sent),
        tokens: tokens,
        appleTokens: appleTokens,
        nonce: { Nonce.of("raw-nonce") }
    )
}
