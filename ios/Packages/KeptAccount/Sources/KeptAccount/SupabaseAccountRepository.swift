// Port of core/data/account/SupabaseAccountRepository.kt. `SupabaseClients`, which builds the
// client, is in KeptAccountSupabase.

import os

/// `AccountRepository` on Supabase Auth: the ID token from `tokens` (Google) or `appleTokens`
/// (Apple) is exchanged for a Supabase session, which the SDK stores and restores on the next start
/// by itself. `client` is nil when the build has no Supabase key.
public final class SupabaseAccountRepository: AccountRepository {
    private let client: (any SupabaseAccountClient)?
    private let tokens: any GoogleIdTokenSource
    private let appleTokens: any AppleIdTokenSource
    private let nonce: @Sendable () -> Nonce
    private let state: MutableStateFlow<AccountState>
    /// Follows the client's session for as long as the repository lives.
    private let following: Task<Void, Never>?

    public init(
        client: (any SupabaseAccountClient)?,
        tokens: any GoogleIdTokenSource,
        appleTokens: any AppleIdTokenSource,
        nonce: @escaping @Sendable () -> Nonce = { Nonce.random() }
    ) {
        self.client = client
        self.tokens = tokens
        self.appleTokens = appleTokens
        self.nonce = nonce
        if let client {
            let state = MutableStateFlow(Self.accountOf(client.sessionStatus))
            self.state = state
            following = Task {
                for await status in client.sessionStatusChanges() { state.value = Self.accountOf(status) }
            }
        } else {
            state = MutableStateFlow(.signedOut)
            following = nil
        }
    }

    deinit {
        following?.cancel()
    }

    public var current: AccountState { state.value }

    public func account() -> AsyncStream<AccountState> { state.stream() }

    public func signInWithGoogle() async -> SignInResult {
        await signIn(.google)
    }

    public func signInWithApple() async -> SignInResult {
        await signIn(.apple)
    }

    private func signIn(_ provider: IdTokenProvider) async -> SignInResult {
        let r = await attempt(provider)
        // Logged with its cause so a failure on a device can be told apart in the console (#193).
        if case .failed(let cause, let offline) = r {
            let who = provider == .google ? "Google" : "Apple"
            Self.log.warning("Sign in with \(who, privacy: .public) failed (offline=\(offline, privacy: .public)): \(Self.text(cause))")
        }
        return r
    }

    private func attempt(_ provider: IdTokenProvider) async -> SignInResult {
        guard let c = client else { return .failed(cause: AccountFailure(message: "No Supabase key in this build")) }
        let n = nonce()
        let t = switch provider {
        case .google: await tokens.idToken(n.hashed)
        case .apple: await appleTokens.idToken(n.hashed)
        }
        switch t {
        case .cancelled:
            return .cancelled
        case .failed(let cause):
            return .failed(cause: cause)
        case .token(let idToken, let fullName):
            let user: SessionUser
            do {
                user = try await c.signInWithIdToken(provider: provider, idToken: idToken, nonce: n.raw)
            } catch {
                return .failed(cause: error)
            }
            await keep(fullName, for: user, on: c)
            return .success
        }
    }

    /// Stores the name a sheet handed over beside its token, unless the account already has one.
    /// Apple gives the name once, with a person's first sign-in, and never inside the ID token, so
    /// this is the only way it reaches the user's metadata, where Google's name already is. The
    /// user is signed in either way: a name that could not be stored leaves the email as the title.
    private func keep(_ fullName: String?, for user: SessionUser, on c: any SupabaseAccountClient) async {
        guard let fullName, !fullName.allSatisfy(\.isWhitespace), Self.displayName(user.userMetadata) == nil else { return }
        do {
            try await c.updateUser(fullName: fullName)
        } catch {
            Self.log.warning("Signed in, but the name could not be stored: \(Self.text(error))")
        }
    }

    public func signOut() async {
        if let c = client {
            do {
                try await c.signOut()
            } catch {
                // A cancelled task stops here, as a cancelled coroutine does.
                if Task.isCancelled { return }
                // Offline or a server error: the session still ends on the phone (#194, item 3).
                Self.log.warning("Sign out could not reach the server; clearing the session on the phone: \(Self.text(error))")
                do {
                    try await c.clearSession()
                } catch {
                    Self.log.warning("The session could not be cleared on the phone: \(Self.text(error))")
                }
            }
        }
        await forgetGoogleChoice()
    }

    public func clearOnPhone() async {
        do {
            try await client?.clearSession()
        } catch {
            Self.log.warning("Could not clear the restored session on the phone: \(Self.text(error))")
        }
    }

    private func forgetGoogleChoice() async {
        do {
            try await tokens.clear()
        } catch {
            Self.log.warning("Google could not forget the account: \(Self.text(error))")
        }
    }

    public func deleteAccount() async -> DeleteResult {
        guard let c = client else { return .failed(cause: AccountFailure(message: "No Supabase key in this build")) }
        do {
            // The only database call in the app (#195). It carries the user's access token
            // (refreshed first if it expired) and the apikey. The server deletes auth.users for
            // auth.uid() in one statement; a retry after a lost response deletes 0 rows and still
            // succeeds (item 6).
            try await c.rpc(Self.deleteRpc)
        } catch {
            let failed = DeleteResult.failed(cause: error)
            if case .failed(_, let offline) = failed {
                Self.log.warning("Delete account failed (offline=\(offline, privacy: .public)); still signed in: \(Self.text(error))")
            }
            return failed
        }
        // The user no longer exists, so there is no server session to log out of (#195, item 4).
        do {
            try await c.clearSession()
        } catch {
            Self.log.warning("Account deleted, but the session could not be cleared on the phone: \(Self.text(error))")
        }
        await forgetGoogleChoice()
        return .success
    }

    private static let log = Logger(subsystem: "com.zenai.kept.ios", category: "KeptAccount")

    /// An error as a log line. The log keeps it private, so it shows only with a debugger attached.
    private static func text(_ error: (any Error)?) -> String {
        error.map { String(reflecting: $0) } ?? "no cause"
    }

    /// The one server function the app calls (#195); its SQL is in PR #209's migration.
    public static let deleteRpc = "delete_my_account"

    /// A refresh that failed (offline at start with an expired token) keeps the stored session,
    /// so it reads as `AccountState.restoring`, not signed out.
    public static func accountOf(_ s: SessionStatus) -> AccountState {
        switch s {
        case .authenticated(let user): .signedIn(email: user.email, displayName: displayName(user.userMetadata))
        case .notAuthenticated: .signedOut
        case .initializing, .refreshFailure: .restoring
        }
    }

    /// The profile name as Supabase stores it in the user's metadata.
    private static func displayName(_ meta: [String: String]) -> String? {
        ["full_name", "name"].lazy.compactMap { meta[$0] }.first { !$0.allSatisfy(\.isWhitespace) }
    }
}
