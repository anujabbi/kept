// Port of `SupabaseClients` in core/data/account/SupabaseAccountRepository.kt, on supabase-swift.

import Auth
import Foundation
import KeptAccount
import PostgREST
import os

/// The one place the Supabase client is built (#193). Auth, plus PostgREST (#195) for exactly one
/// call: the `delete_my_account` RPC in `SupabaseAccountRepository.deleteAccount`. Nothing in the
/// app calls `from(...)`, so no table is read or written from here (#193, item 7), and the
/// request-path test fails on any other `/rest/v1/` request.
/// A blank URL or key gives no client, and sign-in then fails with the usual error.
public enum SupabaseClients {
    /// The session is kept in the Keychain, the SDK's default store.
    public static func create(url: String, key: String) -> (any SupabaseAccountClient)? {
        create(url: url, key: key, fetch: { try await URLSession.shared.data(for: $0) }, localStorage: AuthClient.Configuration.defaultLocalStorage)
    }

    /// `fetch` stands in for the network and `localStorage` for the Keychain, so tests run without either.
    package static func create(
        url: String,
        key: String,
        fetch: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse),
        localStorage: any AuthLocalStorage
    ) -> (any SupabaseAccountClient)? {
        let url = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty, !key.isEmpty, let base = URL(string: url), let host = base.host(percentEncoded: false) else { return nil }
        return SupabaseSDKClient(base: base, host: host, key: key, fetch: fetch, localStorage: localStorage)
    }
}

/// `SupabaseAccountClient` on supabase-swift's `AuthClient` and `PostgrestClient`.
final class SupabaseSDKClient: SupabaseAccountClient {
    private let auth: AuthClient
    private let postgrest: PostgrestClient
    private let localStorage: any AuthLocalStorage
    private let storageKey: String
    private let status: MutableStateFlow<SessionStatus>
    /// Follows the SDK's auth events for as long as the client lives.
    private let following: Task<Void, Never>

    init(
        base: URL,
        host: String,
        key: String,
        fetch: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse),
        localStorage: any AuthLocalStorage
    ) {
        // The key supabase-swift's full client stores the session under: the project ref as a namespace.
        let storageKey = "sb-\(host.split(separator: ".").first.map(String.init) ?? host)-auth-token"
        let auth = AuthClient(
            url: base.appendingPathComponent("auth/v1"),
            headers: ["apikey": key, "Authorization": "Bearer \(key)"],
            storageKey: storageKey,
            localStorage: localStorage,
            fetch: fetch,
            // The SDK's newer behaviour, and its default from the next major version: a stored
            // session is reported at once, expired or not, and an expired one is then refreshed.
            // The older one reports the session only after trying to refresh it, and raises a
            // runtime issue in debug builds to say so.
            emitLocalSessionAsInitialSession: true
        )
        self.auth = auth
        Self.kept.withLock { $0.append(auth) }
        self.localStorage = localStorage
        self.storageKey = storageKey
        postgrest = PostgrestClient(url: base.appendingPathComponent("rest/v1"), headers: ["apikey": key], logger: nil, fetch: fetch)

        // Read from storage here, so a signed-in user is signed in from the first frame.
        let status = MutableStateFlow(Self.status(of: auth.currentSession))
        self.status = status
        following = Task {
            // The SDK starts refreshing when the app next becomes active; a client made after
            // that would wait for the one after, with an expired token unrefreshed until then.
            await auth.startAutoRefresh()
            // Every event is a reason to read storage again, never a value to trust on its own:
            // an event still on its way when the session is cleared must not bring it back.
            for await _ in auth.authStateChanges { status.value = Self.status(of: auth.currentSession) }
        }
    }

    deinit {
        following.cancel()
    }

    /// supabase-swift stops the process ("Dependencies not found") when one of its own background
    /// tasks, the refresh loop for one, runs on after the client it belongs to is gone. A client
    /// is therefore kept once it is made. The app makes one, and keeps it for as long as it runs.
    private static let kept = OSAllocatedUnfairLock<[AuthClient]>(initialState: [])

    var sessionStatus: SessionStatus { status.value }

    func sessionStatusChanges() -> AsyncStream<SessionStatus> { status.stream() }

    func signInWithIdToken(provider: IdTokenProvider, idToken: String, nonce: String) async throws -> SessionUser {
        let session = try await auth.signInWithIdToken(
            credentials: OpenIDConnectCredentials(provider: Self.provider(provider), idToken: idToken, nonce: nonce)
        )
        readStatus()
        return Self.user(session.user)
    }

    /// This phone's session only, as supabase-kt's `signOut()` does by default: another phone
    /// signed in to the same account stays signed in. (supabase-swift's own default ends them all.)
    /// The SDK removes the stored session before it calls the server, so a failed call still
    /// leaves the phone signed out.
    func signOut() async throws {
        defer { readStatus() }
        try await auth.signOut(scope: .local)
    }

    /// supabase-swift has no call that only forgets the session: `signOut` always tells the
    /// server. The session is therefore removed from the store the SDK was given, which is all
    /// its own sign-out does on the phone; the SDK reads that store on every use and keeps no copy.
    func clearSession() async throws {
        defer { readStatus() }
        do {
            try localStorage.remove(key: storageKey)
        } catch {
            // The Keychain reports "nothing stored" as an error; only a session that is still
            // there is a failure.
            let stillStored: Bool
            do { stillStored = try localStorage.retrieve(key: storageKey) != nil } catch { stillStored = true }
            if stillStored { throw error }
        }
    }

    /// The body is `{}`, as on Android. `auth.session` refreshes an expired access token first.
    func rpc(_ function: String) async throws {
        let token = try await auth.session.accessToken
        try await postgrest.rpc(function, params: NoArguments())
            .setHeader(name: "Authorization", value: "Bearer \(token)")
            .execute()
    }

    func updateUser(fullName: String) async throws {
        try await auth.update(user: UserAttributes(data: ["full_name": .string(fullName)]))
        readStatus()
    }

    private func readStatus() {
        status.value = Self.status(of: auth.currentSession)
    }

    private struct NoArguments: Encodable {}

    static func status(of session: Session?) -> SessionStatus {
        guard let session else { return .notAuthenticated }
        return session.isExpired ? .refreshFailure : .authenticated(user(session.user))
    }

    static func user(_ user: User) -> SessionUser {
        SessionUser(email: user.email, userMetadata: user.userMetadata.compactMapValues(text))
    }

    /// A JSON primitive as its text, as kotlinx's `JsonPrimitive.contentOrNull` gives it.
    private static func text(_ json: AnyJSON) -> String? {
        switch json {
        case .string(let s): s
        case .integer(let i): String(i)
        case .double(let d): String(d)
        case .bool(let b): String(b)
        case .null, .object, .array: nil
        }
    }

    private static func provider(_ provider: IdTokenProvider) -> OpenIDConnectCredentials.Provider {
        switch provider {
        case .google: .google
        case .apple: .apple
        }
    }
}
