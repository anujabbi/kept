import Foundation
import KeptAccountTestSupport
import KeptCore
import Testing

@testable import KeptAccount

/// Port of `SupabaseAccountRepositoryTest` in the Android app's
/// `core/data/account/SupabaseAccountRepositoryTest.kt`.
///
/// Sign in with Google against `SupabaseAccountRepository`, with the account sheet and the Supabase
/// client faked, so every call that would leave the phone is recorded. Covers the token exchange
/// (item 3), a stored session restoring on start (item 4), every failure path (item 6) and that
/// nothing but auth calls leave the phone (item 7).
///
/// The Android test drives the real SDK over a mock HTTP engine. Here the repository is tested
/// against the protocol it is written to, so what Android asserts about a request's method, path,
/// query, headers and JSON body is asserted about the recorded call; the same checks on real
/// requests are in `SupabaseClientsTests`, which drives supabase-swift over a faked network.
struct SupabaseAccountRepositoryTests {
    private let sent = Box<[Sent]>([])

    /// The one RPC the app may call (#195).
    private let rpcName = "delete_my_account"

    private func repo(
        tokens: any GoogleIdTokenSource = Tokens { _ in .token(idToken: "google-id-token") },
        engine: Engine = Engine(),
        sessions: MemorySessionManager = MemorySessionManager(),
        key: String = "publishable-key"
    ) -> SupabaseAccountRepository {
        makeRepo(sent: sent, tokens: tokens, appleTokens: Tokens { _ in .cancelled }, engine: engine, sessions: sessions, key: key)
    }

    /// The state follows the session a moment later; waits for it to read signed out.
    private func awaitSignedOut(_ r: any AccountRepository) async {
        let state = await first(r) { $0 == .signedOut } ?? r.current
        #expect(state == .signedOut)
    }

    @Test func theGoogleTokenAndRawNonceAreExchangedAndTheUserIsSignedIn() async {
        let askedNonce = Box<String?>(nil)
        let r = repo(tokens: Tokens { hashed in
            askedNonce.value = hashed
            return .token(idToken: "google-id-token")
        })
        #expect(await settled(r) == .signedOut)

        #expect(await r.signInWithGoogle() == .success)

        // Google is given the SHA-256 of the nonce; Supabase gets the raw value to check it with.
        #expect(askedNonce.value == Nonce.of("raw-nonce").hashed)
        #expect(askedNonce.value?.count == 64)
        // One exchange, carrying the token, the raw nonce and the provider.
        #expect(sent.value == [.token(provider: .google, idToken: "google-id-token", nonce: "raw-nonce")])
        #expect(await first(r) { $0.isSignedIn } == .signedIn(email: "sam@example.com", displayName: "Sam Rivera"))
    }

    @Test func aStoredSessionRestoresToSignedInWithoutTheAccountSheet() async {
        let sessions = MemorySessionManager(Fixtures.stored())
        let sheetShown = Box(0)
        let r = repo(
            tokens: Tokens { _ in
                sheetShown.update { $0 += 1 }
                return .cancelled
            },
            sessions: sessions
        )
        #expect(await settled(r) == .signedIn(email: "sam@example.com", displayName: "Sam Rivera"))
        #expect(sheetShown.value == 0)
        #expect(sent.value.allSatisfy { $0.isAuth }, "a fresh stored session needs no request")
    }

    @Test func cancellingTheSheetIsCancelledAndNothingIsSent() async {
        let r = repo(tokens: Tokens { _ in .cancelled })
        #expect(await r.signInWithGoogle() == .cancelled)
        #expect(await settled(r) == .signedOut)
        #expect(sent.value.isEmpty)
    }

    @Test func noGoogleAccountOnTheDeviceFailsAndStaysSignedOut() async {
        let r = repo(tokens: Tokens { _ in .failed(cause: AccountFailure(message: "no credential")) })
        #expect(await r.signInWithGoogle().isFailed)
        #expect(await settled(r) == .signedOut)
        #expect(sent.value.isEmpty)
    }

    @Test func noNetworkFailsAndStaysSignedOut() async {
        let r = repo(engine: Engine(fail: URLError(.cannotFindHost)))
        let result = await r.signInWithGoogle()
        #expect(result.offline == true, "\(result) is an offline failure")
        #expect(await settled(r) == .signedOut)
    }

    @Test func supabaseRefusingTheTokenFailsAndStaysSignedOut() async {
        let r = repo(engine: Engine(status: 400))
        let result = await r.signInWithGoogle()
        // Not a connection problem, so the screen must not say "check your connection".
        #expect(result.offline == false, "\(result) is a non-offline failure")
        #expect(await settled(r) == .signedOut)
    }

    @Test func aBuildWithoutAKeyIsSignedOutAndSignInFailsWithoutTheSheet() async {
        let sheetShown = Box(0)
        let r = repo(
            tokens: Tokens { _ in
                sheetShown.update { $0 += 1 }
                return .token(idToken: "t")
            },
            key: ""
        )
        #expect(r.current == .signedOut)
        #expect(await r.signInWithGoogle().isFailed)
        #expect(sheetShown.value == 0)
        #expect(sent.value.isEmpty)
    }

    /// Item 7 (#193, updated for #195): sign-in, restore and sign-out make auth calls only; the one
    /// exception is exactly one call of the `delete_my_account` RPC with no arguments, and only
    /// during a delete. No call carries habit data.
    @Test func onlyAuthCallsLeaveThePhoneAndNoneCarriesHabitData() async throws {
        let stored = Fixtures.stored()
        _ = await settled(repo(sessions: MemorySessionManager(stored)))
        let r = repo()
        _ = await r.signInWithGoogle()
        await r.signOut()
        await awaitSignedOut(r)
        let beforeDelete = sent.value.count
        #expect(beforeDelete > 0)
        #expect(sent.value.allSatisfy { $0.isAuth }, "no /rest/v1/ call outside a delete")

        let d = repo(sessions: MemorySessionManager(stored))
        #expect(await settled(d)?.isSignedIn == true)
        #expect(await d.deleteAccount() == .success)
        let duringDelete = sent.value.dropFirst(beforeDelete).filter { !$0.isAuth }
        try #require(duringDelete.count == 1)
        let rpc = duringDelete[0]
        #expect(rpc == .rpc(function: rpcName, bearer: "access-1"))
        #expect(rpc.body == "{}")

        for s in sent.value {
            #expect(s.isAuth || s == rpc, "\(s) is not an auth call or the delete RPC")
            for word in ["habit", "check", "entry", "goal", "photo", "streak", "exception", "lock", "settings"] {
                #expect(!s.body.lowercased().contains(word), "\(s) sends '\(word)': \(s.body)")
            }
        }
    }

    @Test func theDisplayNameFallsBackToNameAndAFailedRefreshIsNotSignedOut() {
        let user = SessionUser(email: "sam@example.com", userMetadata: ["name": "Sam R", "email": "sam@example.com"])
        #expect(SupabaseAccountRepository.accountOf(.authenticated(user)) == .signedIn(email: "sam@example.com", displayName: "Sam R"))
        #expect(SupabaseAccountRepository.accountOf(.refreshFailure) == .restoring)
    }

    /// Offline, the account sheet is closed as a cancel; that reads as an offline failure, not "cancelled".
    @Test func aCancelWhileOfflineIsAnOfflineFailure() async {
        #expect(IdTokenResult.whenCancelled(true) == .cancelled)
        let offline = IdTokenResult.whenCancelled(false)
        #expect(offline.isFailed)
        let r = await repo(tokens: Tokens { _ in offline }).signInWithGoogle()
        #expect(r.offline == true, "\(r) is an offline failure")
    }

    /// Offline, Play services fails with "[28404] Failed to retrieve an ID token"; that reads as offline too.
    @Test func aCredentialFailureWhileOfflineIsAnOfflineFailure() async {
        let cause = AccountFailure(message: "[28404] Failed to retrieve an ID token")
        let offline = IdTokenResult.whenFailed(online: false, cause: cause)
        let r = await repo(tokens: Tokens { _ in offline }).signInWithGoogle()
        #expect(r.offline == true, "\(r) is an offline failure")
        let online = IdTokenResult.whenFailed(online: true, cause: cause)
        let r2 = await repo(tokens: Tokens { _ in online }).signInWithGoogle()
        #expect(r2.offline == false, "\(r2) is not offline")
    }

    /// Owner-reported (#193): a rejected key or token said "check your connection". Only connection failures do now.
    @Test func onlyConnectionFailuresAreOffline() {
        #expect(SignInResult.failed(cause: URLError(.networkConnectionLost)).offline == true)
        #expect(SignInResult.failed(cause: NSError(domain: "wrapped", code: 1, userInfo: [NSUnderlyingErrorKey: URLError(.timedOut)])).offline == true)
        #expect(SignInResult.failed(cause: AccountFailure(message: "No Supabase key")).offline == false)
        #expect(SignInResult.failed(cause: nil).offline == false)
        // The same through this package's own stand-in for Kotlin's `IOException`.
        #expect(SignInResult.failed(cause: ConnectionFailure(message: "reset")).offline == true)
        #expect(SignInResult.failed(cause: ConnectionFailure(message: "wrapped", cause: AccountFailure(message: "inner"))).offline == true)
        #expect(SignInResult.failed(cause: NSError(domain: "wrapped", code: 1, userInfo: [NSUnderlyingErrorKey: ConnectionFailure(message: "timeout")])).offline == true)
        // A request that was cancelled is not a connection that failed.
        #expect(SignInResult.failed(cause: URLError(.cancelled)).offline == false)
    }

    /// A 401 for a wrong publishable key, as a release build with a placeholder key got on the emulator.
    @Test func aRejectedPublishableKeyIsANonOfflineFailure() async {
        let r = await repo(engine: Engine(status: 401)).signInWithGoogle()
        #expect(r.offline == false, "\(r)")
    }

    // Sign out (#194) ---------------------------------------------------------------------------

    /// Items 3 and 4: sign out tells the server, clears the stored session, and Google forgets the choice.
    @Test func signingOutEndsTheSessionClearsItAndGoogleForgetsTheAccount() async {
        let sessions = MemorySessionManager(Fixtures.stored())
        let tokens = Forgetting()
        let r = repo(tokens: tokens, sessions: sessions)
        #expect(await settled(r)?.isSignedIn == true)

        await r.signOut()

        await awaitSignedOut(r)
        #expect(sessions.loadSession() == nil)
        #expect(tokens.cleared == 1)
        #expect(sent.value == [.logout])
    }

    /// Item 3: offline, sign out still clears the session on the phone and raises nothing.
    @Test func signingOutOfflineStillSignsOutOnThePhone() async {
        let sessions = MemorySessionManager(Fixtures.stored())
        let tokens = Forgetting()
        let r = repo(tokens: tokens, engine: Engine(fail: URLError(.cannotFindHost)), sessions: sessions)
        #expect(await settled(r)?.isSignedIn == true)

        await r.signOut()

        await awaitSignedOut(r)
        #expect(sessions.loadSession() == nil)
        #expect(tokens.cleared == 1)
    }

    /// Item 3: a server error on logout does not keep the user signed in either.
    @Test func signingOutWhenTheServerFailsStillSignsOutOnThePhone() async {
        let sessions = MemorySessionManager(Fixtures.stored())
        let r = repo(engine: Engine(status: 500), sessions: sessions)
        #expect(await settled(r)?.isSignedIn == true)

        await r.signOut()

        await awaitSignedOut(r)
        #expect(sessions.loadSession() == nil)
    }

    /// Item 4: Google failing to forget the account does not keep the user signed in.
    @Test func googleFailingToForgetStillSignsOut() async {
        struct Failing: GoogleIdTokenSource {
            func idToken(_ hashedNonce: String) async -> IdTokenResult { .cancelled }
            func clear() async throws { throw AccountFailure(message: "Google Sign-In gone") }
        }
        let sessions = MemorySessionManager(Fixtures.stored())
        let r = repo(tokens: Failing(), sessions: sessions)
        #expect(await settled(r)?.isSignedIn == true)
        await r.signOut()
        await awaitSignedOut(r)
        #expect(sessions.loadSession() == nil)
    }

    /// Item 6: a fresh start over the same storage after a sign out is signed out, with no sheet.
    @Test func afterSigningOutARestartStaysSignedOut() async {
        let sessions = MemorySessionManager(Fixtures.stored())
        let first = repo(sessions: sessions)
        #expect(await settled(first)?.isSignedIn == true)
        await first.signOut()
        let sheetShown = Box(0)
        let restarted = repo(
            tokens: Tokens { _ in
                sheetShown.update { $0 += 1 }
                return .cancelled
            },
            sessions: sessions
        )
        #expect(await settled(restarted) == .signedOut)
        #expect(sheetShown.value == 0)
    }

    /// Item 7: after signing out, signing in again exchanges a new token and is signed in.
    @Test func afterSigningOutSigningInAgainWorks() async {
        let r = repo(sessions: MemorySessionManager(Fixtures.stored()))
        #expect(await settled(r)?.isSignedIn == true)
        await r.signOut()
        await awaitSignedOut(r)
        #expect(await r.signInWithGoogle() == .success)
        #expect(await first(r) { $0.isSignedIn } == .signedIn(email: "sam@example.com", displayName: "Sam Rivera"))
    }

    /// Without a key there is no session to end; sign out still asks Google to forget, and stays signed out.
    @Test func signingOutWithoutAKeyIsHarmless() async {
        let tokens = Forgetting()
        let r = repo(tokens: tokens, key: "")
        await r.signOut()
        #expect(r.current == .signedOut)
        #expect(tokens.cleared == 1)
        #expect(sent.value.isEmpty)
    }

    // Start fresh after a restore (#319) ----------------------------------------------------------

    /// A sign-in a backup brought back is forgotten on the phone: no server call, and Google is
    /// not asked to forget anything, as the person never chose an account on this install.
    @Test func clearingOnThePhoneEndsTheSessionWithNoServerCall() async {
        let sessions = MemorySessionManager(Fixtures.stored())
        let tokens = Forgetting()
        let r = repo(tokens: tokens, sessions: sessions)
        #expect(await settled(r)?.isSignedIn == true)

        await r.clearOnPhone()

        #expect(sent.value.isEmpty, "nothing is sent")
        await awaitSignedOut(r)
        #expect(sessions.loadSession() == nil)
        #expect(tokens.cleared == 0)
    }

    /// Signed out already, or a build with no key: nothing to clear, nothing thrown.
    @Test func clearingOnThePhoneWithNoSessionDoesNothing() async {
        let r = repo(sessions: MemorySessionManager())
        await awaitSignedOut(r)
        await r.clearOnPhone()
        #expect(sent.value.isEmpty)
        #expect(r.current == .signedOut)
        await NoAccount().clearOnPhone()
    }

    // Delete account (#195) ---------------------------------------------------------------------

    /// Items 3 and 4: one RPC with the user's token, then signed out on the phone, no logout call, Google forgets.
    @Test func deletingCallsTheRpcOnceThenSignsOutOnThePhone() async {
        let sessions = MemorySessionManager(Fixtures.stored())
        let tokens = Forgetting()
        let r = repo(tokens: tokens, sessions: sessions)
        #expect(await settled(r)?.isSignedIn == true)

        #expect(await r.deleteAccount() == .success)

        // The one call, made while the session, and so its access token, was still stored.
        #expect(sent.value == [.rpc(function: rpcName, bearer: "access-1")])
        #expect(sent.value.first?.body == "{}")
        #expect(!sent.value.contains(.logout), "the deleted user is not logged out on the server")
        await awaitSignedOut(r)
        #expect(sessions.loadSession() == nil)
        #expect(tokens.cleared == 1)
    }

    /// Item 4: a restart after a delete stays signed out, with no sheet.
    @Test func afterDeletingARestartStaysSignedOut() async {
        let sessions = MemorySessionManager(Fixtures.stored())
        let first = repo(sessions: sessions)
        #expect(await settled(first)?.isSignedIn == true)
        #expect(await first.deleteAccount() == .success)
        let sheetShown = Box(0)
        let restarted = repo(
            tokens: Tokens { _ in
                sheetShown.update { $0 += 1 }
                return .cancelled
            },
            sessions: sessions
        )
        #expect(await settled(restarted) == .signedOut)
        #expect(sheetShown.value == 0)
    }

    /// Item 5: offline, the delete fails as offline and nothing on the phone changes.
    @Test func deletingOfflineFailsAndKeepsTheUserSignedIn() async {
        let sessions = MemorySessionManager(Fixtures.stored())
        let tokens = Forgetting()
        let r = repo(tokens: tokens, engine: Engine(rpc: { _ in throw URLError(.cannotFindHost) }), sessions: sessions)
        #expect(await settled(r)?.isSignedIn == true)

        let result = await r.deleteAccount()

        #expect(result.offline == true, "\(result) is an offline failure")
        #expect(result.toUi() == DeleteUi.error(message: "Couldn't delete your account. Check your connection and try again."))
        assertStillSignedIn(r, sessions, tokens)
    }

    /// Item 5: a server error fails as not offline, and nothing on the phone changes.
    @Test func aServerErrorFailsTheDeleteAndKeepsTheUserSignedIn() async {
        let sessions = MemorySessionManager(Fixtures.stored())
        let tokens = Forgetting()
        let r = repo(tokens: tokens, engine: Engine(rpc: { _ in 500 }), sessions: sessions)
        #expect(await settled(r)?.isSignedIn == true)

        let result = await r.deleteAccount()

        #expect(result.offline == false, "\(result) is a non-offline failure")
        #expect(result.toUi() == DeleteUi.error(message: "Couldn't delete your account. Try again in a moment."))
        assertStillSignedIn(r, sessions, tokens)
    }

    /// Item 6: the first response is lost; a second tap calls the RPC again and signs out.
    @Test func aRetryAfterALostResponseSignsOut() async {
        let sessions = MemorySessionManager(Fixtures.stored())
        let r = repo(
            engine: Engine(rpc: { n in
                if n == 0 { throw URLError(.networkConnectionLost) }
                return 204
            }),
            sessions: sessions
        )
        #expect(await settled(r)?.isSignedIn == true)

        #expect(await r.deleteAccount().isFailed)
        #expect(r.current.isSignedIn)
        #expect(await r.deleteAccount() == .success)

        await awaitSignedOut(r)
        #expect(sessions.loadSession() == nil)
        #expect(sent.value == [.rpc(function: rpcName, bearer: "access-1"), .rpc(function: rpcName, bearer: "access-1")])
    }

    /// No key, no client: the delete fails without a request.
    @Test func deletingWithoutAKeyFailsAndSendsNothing() async {
        let r = repo(key: "")
        #expect(await r.deleteAccount().isFailed)
        #expect(sent.value.isEmpty)
    }

    private func assertStillSignedIn(_ r: any AccountRepository, _ sessions: MemorySessionManager, _ tokens: Forgetting) {
        #expect(r.current == .signedIn(email: "sam@example.com", displayName: "Sam Rivera"))
        #expect(sessions.loadSession()?.accessToken == "access-1")
        #expect(tokens.cleared == 0, "Google still remembers the choice")
        #expect(!sent.value.contains(.logout))
    }
}
