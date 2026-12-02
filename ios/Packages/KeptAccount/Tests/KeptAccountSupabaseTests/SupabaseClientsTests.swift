import Auth
import Foundation
import KeptAccount
import KeptAccountTestSupport
import KeptCore
import Testing

@testable import KeptAccountSupabase

/// `SupabaseAccountRepositoryTest` from the Android app once more, this time as it runs there:
/// against the real SDK (supabase-swift here), with the account sheets faked, the network
/// replaced by one that records every request, and the session kept in memory. What Android
/// asserts about a request's method, path, query, headers and body is asserted here on requests
/// the SDK really built. `SupabaseAccountRepositoryTests` has the same tests against a faked client.
///
/// supabase-swift retries a failed auth request once, a second later, so a test of a failure
/// takes that second and may see the request twice.
struct SupabaseClientsTests {
    /// Not a host that exists: even a request that slipped past the faked network would go nowhere.
    private let url = "https://project-ref.supabase.invalid"

    private func repo(
        tokens: any GoogleIdTokenSource = Tokens { _ in .token(idToken: "google-id-token") },
        appleTokens: any AppleIdTokenSource = Tokens { _ in .cancelled },
        network: Network,
        sessions: MemoryStorage = MemoryStorage(),
        key: String = "publishable-key"
    ) -> SupabaseAccountRepository {
        SupabaseAccountRepository(
            client: SupabaseClients.create(url: url, key: key, fetch: network.fetch, localStorage: sessions),
            tokens: tokens,
            appleTokens: appleTokens,
            nonce: { Nonce.of("raw-nonce") }
        )
    }

    /// The Kotlin tests' `MemorySessionManager(stored())`: a store holding the session an earlier
    /// run left there, in the form the SDK keeps it. `expiresIn` below zero stores one already
    /// expired. No client writes it: a second live client over the same store would refresh the
    /// session behind the test's back.
    private func stored(expiresIn: TimeInterval = 3600) throws -> MemoryStorage {
        let sessions = MemoryStorage()
        let session = try AuthClient.Configuration.jsonDecoder.decode(Session.self, from: Data(sessionJson(expiresIn: expiresIn).utf8))
        try sessions.store(key: MemoryStorage.sessionKey, value: JSONEncoder().encode(session))
        try #require(sessions.loadSession()?.accessToken == "access-1")
        return sessions
    }

    /// The state follows the session a moment later; waits for it to read signed out.
    private func awaitSignedOut(_ r: any AccountRepository) async {
        let state = await first(r) { $0 == .signedOut } ?? r.current
        #expect(state == .signedOut)
    }

    private func assertStillSignedIn(_ r: any AccountRepository, _ sessions: MemoryStorage, _ tokens: Forgetting, _ network: Network) {
        #expect(r.current == .signedIn(email: "sam@example.com", displayName: "Sam Rivera"))
        #expect(sessions.loadSession()?.accessToken == "access-1")
        #expect(tokens.cleared == 0, "Google still remembers the choice")
        #expect(!network.sent.contains { $0.path == "/auth/v1/logout" })
    }

    // Sign in (#193) ----------------------------------------------------------------------------

    @Test func theGoogleTokenAndRawNonceAreExchangedAndTheUserIsSignedIn() async throws {
        let network = Network()
        let sessions = MemoryStorage()
        let askedNonce = Box<String?>(nil)
        let r = repo(
            tokens: Tokens { hashed in
                askedNonce.value = hashed
                return .token(idToken: "google-id-token")
            },
            network: network,
            sessions: sessions
        )
        // Nothing stored reads as signed out at once: there is no moment of "restoring".
        #expect(r.current == .signedOut)

        #expect(await r.signInWithGoogle() == .success)

        // Google is given the SHA-256 of the nonce; Supabase gets the raw value to check it with.
        #expect(askedNonce.value == Nonce.of("raw-nonce").hashed)
        #expect(askedNonce.value?.count == 64)
        try #require(network.sent.count == 1)
        let exchange = network.sent[0]
        #expect(exchange.method == "POST")
        #expect(exchange.path == "/auth/v1/token")
        #expect(exchange.query == "grant_type=id_token")
        #expect(exchange.apikey == "publishable-key")
        let body = try #require(try JSONSerialization.jsonObject(with: Data(exchange.body.utf8)) as? [String: Any])
        #expect(body["id_token"] as? String == "google-id-token", "\(exchange.body)")
        #expect(body["nonce"] as? String == "raw-nonce", "\(exchange.body)")
        #expect(body["provider"] as? String == "google", "\(exchange.body)")
        #expect(await first(r) { $0.isSignedIn } == .signedIn(email: "sam@example.com", displayName: "Sam Rivera"))
        #expect(sessions.loadSession()?.accessToken == "access-1")
    }

    @Test func aStoredSessionRestoresToSignedInWithoutTheAccountSheet() async throws {
        let sessions = try stored()
        let network = Network()
        let sheetShown = Box(0)
        let r = repo(
            tokens: Tokens { _ in
                sheetShown.update { $0 += 1 }
                return .cancelled
            },
            network: network,
            sessions: sessions
        )
        // Read from the store as the client is made, so the first state is already the right one.
        #expect(r.current == .signedIn(email: "sam@example.com", displayName: "Sam Rivera"))
        #expect(await settled(r) == .signedIn(email: "sam@example.com", displayName: "Sam Rivera"))
        #expect(sheetShown.value == 0)
        try await Task.sleep(for: .milliseconds(200))
        #expect(network.sent.isEmpty, "a fresh stored session needs no request")
        #expect(r.current == .signedIn(email: "sam@example.com", displayName: "Sam Rivera"))
    }

    @Test func cancellingTheSheetIsCancelledAndNothingIsSent() async {
        let network = Network()
        let r = repo(tokens: Tokens { _ in .cancelled }, network: network)
        #expect(await r.signInWithGoogle() == .cancelled)
        #expect(await settled(r) == .signedOut)
        #expect(network.sent.isEmpty)
    }

    @Test func noNetworkFailsAndStaysSignedOut() async {
        let network = Network(Engine(fail: URLError(.cannotFindHost)))
        let sessions = MemoryStorage()
        let r = repo(network: network, sessions: sessions)
        let result = await r.signInWithGoogle()
        #expect(result.offline == true, "\(result) is an offline failure")
        #expect(result.toUi() == SignInUi.error(message: "Couldn't sign in. Check your connection and try again."))
        #expect(await settled(r) == .signedOut)
        #expect(sessions.isEmpty)
    }

    @Test func supabaseRefusingTheTokenFailsAndStaysSignedOut() async {
        let network = Network(Engine(status: 400))
        let r = repo(network: network)
        let result = await r.signInWithGoogle()
        // Not a connection problem, so the screen must not say "check your connection".
        #expect(result.offline == false, "\(result) is a non-offline failure")
        #expect(result.toUi() == SignInUi.error(message: "Couldn't sign in. Try again in a moment."))
        #expect(await settled(r) == .signedOut)
    }

    /// A 401 for a wrong publishable key, as a release build with a placeholder key got on the emulator.
    @Test func aRejectedPublishableKeyIsANonOfflineFailure() async {
        let r = await repo(network: Network(Engine(status: 401))).signInWithGoogle()
        #expect(r.offline == false, "\(r)")
    }

    @Test func aBuildWithoutAKeyIsSignedOutAndSignInFailsWithoutTheSheet() async {
        let network = Network()
        let sheetShown = Box(0)
        let r = repo(
            tokens: Tokens { _ in
                sheetShown.update { $0 += 1 }
                return .token(idToken: "t")
            },
            network: network,
            key: ""
        )
        #expect(r.current == .signedOut)
        #expect(await r.signInWithGoogle().isFailed)
        #expect(sheetShown.value == 0)
        #expect(network.sent.isEmpty)
    }

    /// A blank URL or key gives no client, and with no client the app gets `NoAccount`, whose
    /// sign-in fails with the line a keyless Android build shows.
    @Test func aBlankUrlOrKeyGivesNoClientAndNoClientGivesNoAccount() async {
        let network = Network()
        func client(_ url: String, _ key: String) -> (any SupabaseAccountClient)? {
            SupabaseClients.create(url: url, key: key, fetch: network.fetch, localStorage: MemoryStorage())
        }
        #expect(client(url, "publishable-key") != nil)
        #expect(client(url, "") == nil)
        #expect(client(url, "  ") == nil)
        #expect(client("", "publishable-key") == nil)
        #expect(client(" \n", "publishable-key") == nil)
        #expect(client("not a url", "publishable-key") == nil)

        let none = AccountModule.accountRepository(client: nil, tokens: Forgetting(), appleTokens: Tokens { _ in .cancelled })
        #expect(none is NoAccount)
        #expect(none.current == .signedOut)
        #expect(await none.signInWithGoogle().toUi() == SignInUi.error(message: "Couldn't sign in. Try again in a moment."))
        #expect(await none.signInWithApple().toUi() == SignInUi.error(message: "Couldn't sign in. Try again in a moment."))
        let some = AccountModule.accountRepository(client: client(url, "publishable-key"), tokens: Forgetting(), appleTokens: Tokens { _ in .cancelled })
        #expect(some is SupabaseAccountRepository)
        #expect(network.sent.isEmpty)
    }

    /// The URL scheme the app must declare for Google's redirect: the client id, reversed.
    @Test func googlesUrlSchemeIsTheClientIdReversed() {
        #expect(AccountModule.googleURLScheme("1234-AbCd.apps.googleusercontent.com") == "com.googleusercontent.apps.1234-abcd")
    }

    /// Item 7 (#193, updated for #195): sign-in, restore and sign-out make auth calls only; the one
    /// exception is exactly one `POST /rest/v1/rpc/delete_my_account` with body `{}`, and only
    /// during a delete. No body carries habit data.
    @Test func onlyAuthCallsLeaveThePhoneAndNoneCarriesHabitData() async throws {
        let network = Network()
        _ = await settled(repo(network: network, sessions: try stored()))
        let r = repo(network: network)
        _ = await r.signInWithGoogle()
        await r.signOut()
        await awaitSignedOut(r)
        let beforeDelete = network.sent.count
        #expect(beforeDelete > 0)
        #expect(!network.sent.contains { $0.path.hasPrefix("/rest/") }, "no /rest/v1/ call outside a delete")

        let d = repo(network: network, sessions: try stored())
        #expect(await settled(d)?.isSignedIn == true)
        #expect(await d.deleteAccount() == .success)
        let duringDelete = network.sent.dropFirst(beforeDelete).filter { !$0.path.hasPrefix("/auth/v1/") }
        try #require(duringDelete.count == 1)
        let rpc = duringDelete[0]
        #expect(rpc.path == rpcPath)
        #expect(rpc.method == "POST")
        #expect(rpc.body == "{}")

        for s in network.sent {
            #expect(s.path.hasPrefix("/auth/v1/") || s == rpc, "\(s.path) is not an auth call or the delete RPC")
            for word in ["habit", "check", "entry", "goal", "photo", "streak", "exception", "lock", "settings"] {
                #expect(!s.body.lowercased().contains(word), "\(s.path) sends '\(word)': \(s.body)")
            }
        }
    }

    /// The name is the metadata's `full_name`, else its `name`; a blank one is no name.
    @Test func theDisplayNameFallsBackToName() async {
        func signedIn(_ json: String) async -> AccountState? {
            let r = repo(network: Network(Engine(session: { _ in json })))
            _ = await r.signInWithGoogle()
            return await first(r) { $0.isSignedIn }
        }
        #expect(await signedIn(sessionJson(fullName: "Sam R", nameKey: "name")) == .signedIn(email: "sam@example.com", displayName: "Sam R"))
        #expect(await signedIn(sessionJson(fullName: " ")) == .signedIn(email: "sam@example.com", displayName: nil))
        #expect(await signedIn(sessionJson(fullName: nil)) == .signedIn(email: "sam@example.com", displayName: nil))
    }

    // Restoring: an expired session at start ----------------------------------------------------

    /// A stored session whose access token has run out is not signed out: it is restoring until
    /// the SDK has refreshed it, then signed in.
    @Test func anExpiredStoredSessionIsRestoringUntilItIsRefreshed() async throws {
        let sessions = try stored(expiresIn: -60)
        let gate = Gate()
        let network = Network(Engine(session: { _ in sessionJson(access: "access-2", refresh: "refresh-2") }, before: { _ in await gate.wait() }))
        let r = repo(network: network, sessions: sessions)

        #expect(r.current == .restoring)
        #expect(await eventually { !network.sent.isEmpty })
        #expect(r.current == .restoring)
        gate.open()

        #expect(await settled(r) == .signedIn(email: "sam@example.com", displayName: "Sam Rivera"))
        #expect(network.sent.allSatisfy { $0.path == "/auth/v1/token" && $0.query == "grant_type=refresh_token" })
        #expect(network.sent.first?.body.contains("refresh-1") == true)
        #expect(sessions.loadSession()?.accessToken == "access-2")
    }

    /// Offline at start with an expired token: the refresh fails, the stored session is kept, and
    /// the account reads as restoring, not signed out.
    @Test func aFailedRefreshAtStartIsNotSignedOut() async throws {
        let sessions = try stored(expiresIn: -60)
        let network = Network(Engine(fail: URLError(.notConnectedToInternet)))
        let r = repo(network: network, sessions: sessions)

        #expect(r.current == .restoring)
        // The refresh and its one retry.
        #expect(await eventually { network.sent.count >= 2 })
        try await Task.sleep(for: .milliseconds(200))
        #expect(r.current == .restoring)
        #expect(sessions.loadSession()?.accessToken == "access-1")
    }

    /// The server no longer knows the refresh token (signed out elsewhere, or the account was
    /// deleted from another phone): that is signed out, and the dead session is removed.
    @Test func aRefreshTheServerRefusesAtStartIsSignedOut() async throws {
        let sessions = try stored(expiresIn: -60)
        let refusing = RefusingRefresh()
        let r = SupabaseAccountRepository(
            client: SupabaseClients.create(url: url, key: "publishable-key", fetch: refusing.fetch, localStorage: sessions),
            tokens: Forgetting(),
            appleTokens: Tokens { _ in .cancelled }
        )
        #expect(await settled(r) == .signedOut)
        #expect(sessions.loadSession() == nil)
    }

    // Sign out (#194) ---------------------------------------------------------------------------

    /// Items 3 and 4: sign out calls /auth/v1/logout, clears the stored session, and Google forgets the choice.
    @Test func signingOutEndsTheSessionClearsItAndGoogleForgetsTheAccount() async throws {
        let sessions = try stored()
        let network = Network()
        let tokens = Forgetting()
        let r = repo(tokens: tokens, network: network, sessions: sessions)
        #expect(await settled(r)?.isSignedIn == true)

        await r.signOut()

        await awaitSignedOut(r)
        #expect(sessions.loadSession() == nil)
        #expect(tokens.cleared == 1)
        try #require(network.sent.count == 1)
        let logout = network.sent[0]
        #expect(logout.method == "POST")
        #expect(logout.path == "/auth/v1/logout")
        // This phone's session only, as on Android: another phone on the account stays signed in.
        #expect(logout.query == "scope=local")
        #expect(logout.bearer == "Bearer access-1")
        #expect(logout.apikey == "publishable-key")
    }

    /// Item 3: offline, sign out still clears the session on the phone and raises nothing.
    @Test func signingOutOfflineStillSignsOutOnThePhone() async throws {
        let sessions = try stored()
        let tokens = Forgetting()
        let r = repo(tokens: tokens, network: Network(Engine(fail: URLError(.cannotFindHost))), sessions: sessions)
        #expect(await settled(r)?.isSignedIn == true)

        await r.signOut()

        await awaitSignedOut(r)
        #expect(sessions.loadSession() == nil)
        #expect(sessions.isEmpty)
        #expect(tokens.cleared == 1)
    }

    /// Item 3: a server error on logout does not keep the user signed in either.
    @Test func signingOutWhenTheServerFailsStillSignsOutOnThePhone() async throws {
        let sessions = try stored()
        let tokens = Forgetting()
        let r = repo(tokens: tokens, network: Network(Engine(status: 500)), sessions: sessions)
        #expect(await settled(r)?.isSignedIn == true)

        await r.signOut()

        await awaitSignedOut(r)
        #expect(sessions.loadSession() == nil)
        #expect(tokens.cleared == 1)
    }

    /// Item 6: a fresh start over the same storage after a sign out is signed out, with no sheet.
    @Test func afterSigningOutARestartStaysSignedOut() async throws {
        let sessions = try stored()
        let network = Network()
        let first = repo(network: network, sessions: sessions)
        #expect(await settled(first)?.isSignedIn == true)
        await first.signOut()
        let sheetShown = Box(0)
        let restarted = repo(
            tokens: Tokens { _ in
                sheetShown.update { $0 += 1 }
                return .cancelled
            },
            network: network,
            sessions: sessions
        )
        #expect(restarted.current == .signedOut)
        #expect(await settled(restarted) == .signedOut)
        #expect(sheetShown.value == 0)
    }

    /// Item 7: after signing out, signing in again exchanges a new token and is signed in.
    @Test func afterSigningOutSigningInAgainWorks() async throws {
        let r = repo(network: Network(), sessions: try stored())
        #expect(await settled(r)?.isSignedIn == true)
        await r.signOut()
        await awaitSignedOut(r)
        #expect(await r.signInWithGoogle() == .success)
        #expect(await first(r) { $0.isSignedIn } == .signedIn(email: "sam@example.com", displayName: "Sam Rivera"))
    }

    // Delete account (#195) ---------------------------------------------------------------------

    /// Items 3 and 4: one RPC with the user's token, then signed out on the phone, no logout call, Google forgets.
    @Test func deletingCallsTheRpcOnceThenSignsOutOnThePhone() async throws {
        let sessions = try stored()
        let network = Network()
        let tokens = Forgetting()
        let r = repo(tokens: tokens, network: network, sessions: sessions)
        #expect(await settled(r)?.isSignedIn == true)

        #expect(await r.deleteAccount() == .success)

        try #require(network.sent.count == 1)
        let rpc = network.sent[0]
        #expect(rpc.method == "POST")
        #expect(rpc.path == rpcPath)
        #expect(rpc.bearer == "Bearer access-1")
        #expect(rpc.apikey == "publishable-key")
        #expect(rpc.body == "{}")
        await awaitSignedOut(r)
        #expect(sessions.loadSession() == nil)
        #expect(sessions.isEmpty)
        #expect(tokens.cleared == 1)
        try await Task.sleep(for: .milliseconds(200))
        #expect(!network.sent.contains { $0.path == "/auth/v1/logout" }, "the deleted user is not logged out on the server")
        #expect(network.sent.count == 1)
    }

    /// Item 4: a restart after a delete stays signed out, with no sheet.
    @Test func afterDeletingARestartStaysSignedOut() async throws {
        let sessions = try stored()
        let network = Network()
        let first = repo(network: network, sessions: sessions)
        #expect(await settled(first)?.isSignedIn == true)
        #expect(await first.deleteAccount() == .success)
        let sheetShown = Box(0)
        let restarted = repo(
            tokens: Tokens { _ in
                sheetShown.update { $0 += 1 }
                return .cancelled
            },
            network: network,
            sessions: sessions
        )
        #expect(await settled(restarted) == .signedOut)
        #expect(sheetShown.value == 0)
    }

    /// Item 5: offline, the delete fails as offline and nothing on the phone changes.
    @Test func deletingOfflineFailsAndKeepsTheUserSignedIn() async throws {
        let sessions = try stored()
        let network = Network(Engine(rpc: { _ in throw URLError(.cannotFindHost) }))
        let tokens = Forgetting()
        let r = repo(tokens: tokens, network: network, sessions: sessions)
        #expect(await settled(r)?.isSignedIn == true)

        let result = await r.deleteAccount()

        #expect(result.offline == true, "\(result) is an offline failure")
        #expect(result.toUi() == DeleteUi.error(message: "Couldn't delete your account. Check your connection and try again."))
        assertStillSignedIn(r, sessions, tokens, network)
        // The delete is asked for once: the SDK does not send a failed POST again by itself.
        #expect(network.sent.map(\.path) == [rpcPath])
    }

    /// Item 5: a server error fails as not offline, and nothing on the phone changes.
    @Test func aServerErrorFailsTheDeleteAndKeepsTheUserSignedIn() async throws {
        let sessions = try stored()
        let network = Network(Engine(rpc: { _ in 500 }))
        let tokens = Forgetting()
        let r = repo(tokens: tokens, network: network, sessions: sessions)
        #expect(await settled(r)?.isSignedIn == true)

        let result = await r.deleteAccount()

        #expect(result.offline == false, "\(result) is a non-offline failure")
        #expect(result.toUi() == DeleteUi.error(message: "Couldn't delete your account. Try again in a moment."))
        assertStillSignedIn(r, sessions, tokens, network)
    }

    /// Item 6: the first response is lost; a second tap calls the RPC again and signs out.
    @Test func aRetryAfterALostResponseSignsOut() async throws {
        let sessions = try stored()
        let network = Network(Engine(rpc: { n in
            if n == 0 { throw URLError(.networkConnectionLost) }
            return 204
        }))
        let r = repo(network: network, sessions: sessions)
        #expect(await settled(r)?.isSignedIn == true)

        #expect(await r.deleteAccount().isFailed)
        #expect(r.current.isSignedIn)
        #expect(await r.deleteAccount() == .success)

        await awaitSignedOut(r)
        #expect(sessions.loadSession() == nil)
        #expect(network.sent.map(\.path) == [rpcPath, rpcPath])
        #expect(network.sent.map(\.bearer) == ["Bearer access-1", "Bearer access-1"])
    }

    /// No key, no client: the delete fails without a request.
    @Test func deletingWithoutAKeyFailsAndSendsNothing() async {
        let network = Network()
        let r = repo(network: network, key: "")
        #expect(await r.deleteAccount().isFailed)
        #expect(network.sent.isEmpty)
    }

    /// The delete carries the user's access token, refreshed first if it has expired.
    @Test func anExpiredAccessTokenIsRefreshedBeforeTheDelete() async throws {
        let sessions = try stored(expiresIn: -60)
        let network = Network(Engine(session: { _ in sessionJson(access: "access-2", refresh: "refresh-2") }))
        let r = repo(network: network, sessions: sessions)
        #expect(await settled(r)?.isSignedIn == true)

        #expect(await r.deleteAccount() == .success)

        let rpcs = network.sent.filter { $0.path == rpcPath }
        #expect(rpcs.map(\.bearer) == ["Bearer access-2"])
        #expect(network.sent.filter { $0.path != rpcPath }.allSatisfy { $0.query == "grant_type=refresh_token" })
        await awaitSignedOut(r)
        #expect(sessions.loadSession() == nil)
    }

    // Sign in with Apple ------------------------------------------------------------------------

    /// The Apple token is exchanged as Google's is, with Apple as the provider; the name Apple
    /// hands over beside it is then stored in the user's metadata, which is where it is read from.
    @Test func theAppleTokenIsExchangedAndTheNameAppleGivesIsStored() async throws {
        let network = Network(Engine(session: { _ in sessionJson(fullName: nil) }))
        let sessions = MemoryStorage()
        let askedNonce = Box<String?>(nil)
        let r = repo(
            appleTokens: Tokens { hashed in
                askedNonce.value = hashed
                return .token(idToken: "apple-id-token", fullName: "Sam Rivera")
            },
            network: network,
            sessions: sessions
        )

        #expect(await r.signInWithApple() == .success)

        #expect(askedNonce.value == Nonce.of("raw-nonce").hashed)
        try #require(network.sent.count == 2)
        let exchange = network.sent[0]
        #expect(exchange.method == "POST")
        #expect(exchange.path == "/auth/v1/token")
        #expect(exchange.query == "grant_type=id_token")
        let body = try #require(try JSONSerialization.jsonObject(with: Data(exchange.body.utf8)) as? [String: Any])
        #expect(body["id_token"] as? String == "apple-id-token", "\(exchange.body)")
        #expect(body["nonce"] as? String == "raw-nonce", "\(exchange.body)")
        #expect(body["provider"] as? String == "apple", "\(exchange.body)")

        let update = network.sent[1]
        #expect(update.method == "PUT")
        #expect(update.path == "/auth/v1/user")
        #expect(update.bearer == "Bearer access-1")
        let sentName = try #require(try JSONSerialization.jsonObject(with: Data(update.body.utf8)) as? [String: Any])
        #expect(sentName["data"] as? [String: String] == ["full_name": "Sam Rivera"], "\(update.body)")
        #expect(sentName.count == 1, "\(update.body)")

        #expect(await first(r) { $0 == .signedIn(email: "sam@example.com", displayName: "Sam Rivera") } != nil)
        // The name is in the stored session, so a restart shows it with no request.
        let restarted = repo(network: Network(), sessions: sessions)
        #expect(restarted.current == .signedIn(email: "sam@example.com", displayName: "Sam Rivera"))
    }

    /// Apple's name parts become one line; a part that is missing or blank is left out.
    @Test func applesNameIsTheGivenAndFamilyNames() {
        func name(_ given: String?, _ family: String?) -> PersonNameComponents {
            PersonNameComponents(givenName: given, familyName: family)
        }
        #expect(AppleName.full(name("Sam", "Rivera")) == "Sam Rivera")
        #expect(AppleName.full(name("Sam", nil)) == "Sam")
        #expect(AppleName.full(name(" ", "Rivera")) == "Rivera")
        #expect(AppleName.full(name(nil, nil)) == nil)
        #expect(AppleName.full(name("", " ")) == nil)
        #expect(AppleName.full(nil) == nil)
    }

    /// A later sign-in, or one where Apple gives no name: nothing is stored and the email is the title.
    @Test func withoutANameFromAppleOnlyTheTokenIsSent() async throws {
        let network = Network(Engine(session: { _ in sessionJson(fullName: nil) }))
        let r = repo(appleTokens: Tokens { _ in .token(idToken: "apple-id-token") }, network: network)
        #expect(await r.signInWithApple() == .success)
        #expect(await first(r) { $0.isSignedIn } == .signedIn(email: "sam@example.com", displayName: nil))
        #expect(network.sent.map(\.path) == ["/auth/v1/token"])
    }
}

/// A server that refuses every refresh the way Supabase does for a token it no longer knows.
private struct RefusingRefresh: Sendable {
    func fetch(_ request: URLRequest) async throws -> (Data, URLResponse) {
        guard let url = request.url, let response = HTTPURLResponse(url: url, statusCode: 400, httpVersion: "HTTP/1.1", headerFields: nil) else {
            throw URLError(.badURL)
        }
        return (Data(#"{"error_code":"refresh_token_not_found","msg":"Invalid Refresh Token: Refresh Token Not Found"}"#.utf8), response)
    }
}
