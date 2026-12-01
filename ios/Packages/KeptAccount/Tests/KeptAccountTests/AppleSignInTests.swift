import Foundation
import KeptAccountTestSupport
import KeptCore
import Testing

@testable import KeptAccount

/// Sign in with Apple, which the Android app does not have. The Google tests of
/// `SupabaseAccountRepositoryTests` mirrored for Apple's sheet, then what is Apple's alone: the
/// name comes beside the token, once, and has to be stored.
struct AppleSignInTests {
    private let sent = Box<[Sent]>([])

    /// Google's sheet counts how often it is shown and forgotten: for Apple, never and on sign out.
    private let google = Forgetting()
    private let googleShown = Box(0)

    private func repo(
        appleTokens: any AppleIdTokenSource = Tokens { _ in .token(idToken: "apple-id-token") },
        engine: Engine = Engine(),
        sessions: MemorySessionManager = MemorySessionManager(),
        key: String = "publishable-key"
    ) -> SupabaseAccountRepository {
        let tokens = Tokens { [googleShown] _ in
            googleShown.update { $0 += 1 }
            return .cancelled
        }
        return makeRepo(sent: sent, tokens: tokens, appleTokens: appleTokens, engine: engine, sessions: sessions, key: key)
    }

    @Test func theAppleTokenAndRawNonceAreExchangedAndTheUserIsSignedIn() async {
        let askedNonce = Box<String?>(nil)
        let r = repo(appleTokens: Tokens { hashed in
            askedNonce.value = hashed
            return .token(idToken: "apple-id-token")
        })
        #expect(await settled(r) == .signedOut)

        #expect(await r.signInWithApple() == .success)

        // Apple is given the SHA-256 of the nonce; Supabase gets the raw value to check it with.
        #expect(askedNonce.value == Nonce.of("raw-nonce").hashed)
        #expect(askedNonce.value?.count == 64)
        #expect(sent.value == [.token(provider: .apple, idToken: "apple-id-token", nonce: "raw-nonce")])
        // Apple's token names no one, so the email is all there is to show.
        #expect(await first(r) { $0.isSignedIn } == .signedIn(email: "sam@example.com", displayName: nil))
        #expect(googleShown.value == 0)
    }

    @Test func cancellingTheAppleSheetIsCancelledAndNothingIsSent() async {
        let r = repo(appleTokens: Tokens { _ in .cancelled })
        let result = await r.signInWithApple()
        #expect(result == .cancelled)
        #expect(result.toUi() == SignInUi.error(message: "Sign-in cancelled."))
        #expect(await settled(r) == .signedOut)
        #expect(sent.value.isEmpty)
    }

    @Test func aFailedAppleSheetFailsAndStaysSignedOut() async {
        let r = repo(appleTokens: Tokens { _ in .failed(cause: AccountFailure(message: "not signed in to iCloud")) })
        let result = await r.signInWithApple()
        #expect(result.offline == false)
        #expect(result.toUi() == SignInUi.error(message: "Couldn't sign in. Try again in a moment."))
        #expect(await settled(r) == .signedOut)
        #expect(sent.value.isEmpty)
    }

    @Test func noNetworkFailsAppleSignInAndStaysSignedOut() async {
        let r = repo(engine: Engine(fail: URLError(.cannotFindHost)))
        let result = await r.signInWithApple()
        #expect(result.offline == true, "\(result) is an offline failure")
        #expect(result.toUi() == SignInUi.error(message: "Couldn't sign in. Check your connection and try again."))
        #expect(await settled(r) == .signedOut)
    }

    @Test func supabaseRefusingTheAppleTokenFailsAndStaysSignedOut() async {
        let r = repo(engine: Engine(status: 400))
        let result = await r.signInWithApple()
        #expect(result.offline == false, "\(result) is a non-offline failure")
        #expect(await settled(r) == .signedOut)
    }

    @Test func aBuildWithoutAKeyFailsAppleSignInWithoutTheSheet() async {
        let sheetShown = Box(0)
        let r = repo(
            appleTokens: Tokens { _ in
                sheetShown.update { $0 += 1 }
                return .token(idToken: "t")
            },
            key: ""
        )
        #expect(r.current == .signedOut)
        #expect(await r.signInWithApple().isFailed)
        #expect(sheetShown.value == 0)
        #expect(sent.value.isEmpty)
    }

    /// Offline, a closed sheet and a failed one both read as the connection line, as for Google.
    @Test func anAppleSheetClosedOrFailedWhileOfflineIsAnOfflineFailure() async {
        let closed = await repo(appleTokens: Tokens { _ in IdTokenResult.whenCancelled(false) }).signInWithApple()
        #expect(closed.offline == true, "\(closed) is an offline failure")
        let cause = AccountFailure(message: "The operation couldn't be completed")
        let failed = await repo(appleTokens: Tokens { _ in IdTokenResult.whenFailed(online: false, cause: cause) }).signInWithApple()
        #expect(failed.offline == true, "\(failed) is an offline failure")
        let online = await repo(appleTokens: Tokens { _ in IdTokenResult.whenFailed(online: true, cause: cause) }).signInWithApple()
        #expect(online.offline == false, "\(online) is not offline")
    }

    // The name ------------------------------------------------------------------------------------

    /// A person's first sign-in: Apple hands the name over beside the token, and it is stored in
    /// the user's metadata, so the account shows it now and on every later start.
    @Test func theNameAppleGivesOnTheFirstSignInIsStoredAndShown() async {
        let sessions = MemorySessionManager()
        let r = repo(appleTokens: Tokens { _ in .token(idToken: "apple-id-token", fullName: "Sam Rivera") }, sessions: sessions)

        #expect(await r.signInWithApple() == .success)

        #expect(sent.value == [
            .token(provider: .apple, idToken: "apple-id-token", nonce: "raw-nonce"),
            .user(fullName: "Sam Rivera"),
        ])
        #expect(await first(r) { $0 == .signedIn(email: "sam@example.com", displayName: "Sam Rivera") } != nil)
        // A restart over the same storage reads the name from the stored session, with no sheet.
        let restarted = repo(appleTokens: Tokens { _ in .cancelled }, sessions: sessions)
        #expect(await settled(restarted) == .signedIn(email: "sam@example.com", displayName: "Sam Rivera"))
    }

    /// A later sign-in: Apple gives no name, and the one stored the first time comes back from the server.
    @Test func onALaterSignInTheNameComesFromTheAccount() async {
        let r = repo(engine: Engine(appleUser: Fixtures.sam))
        #expect(await r.signInWithApple() == .success)
        #expect(sent.value == [.token(provider: .apple, idToken: "apple-id-token", nonce: "raw-nonce")])
        #expect(await first(r) { $0.isSignedIn } == .signedIn(email: "sam@example.com", displayName: "Sam Rivera"))
    }

    /// The account's own name wins: a name already there is not overwritten by the one Apple gives.
    @Test func aNameAlreadyOnTheAccountIsKept() async {
        let r = repo(
            appleTokens: Tokens { _ in .token(idToken: "apple-id-token", fullName: "S. Rivera") },
            engine: Engine(appleUser: Fixtures.sam)
        )
        #expect(await r.signInWithApple() == .success)
        #expect(sent.value == [.token(provider: .apple, idToken: "apple-id-token", nonce: "raw-nonce")])
        #expect(await first(r) { $0.isSignedIn } == .signedIn(email: "sam@example.com", displayName: "Sam Rivera"))
    }

    /// Apple may hand over an empty name (the person cleared it in the sheet); nothing is stored then.
    @Test func aBlankNameIsNotStored() async {
        let r = repo(appleTokens: Tokens { _ in .token(idToken: "apple-id-token", fullName: "  ") })
        #expect(await r.signInWithApple() == .success)
        #expect(sent.value == [.token(provider: .apple, idToken: "apple-id-token", nonce: "raw-nonce")])
    }

    /// The name is a nicety: failing to store it does not fail the sign-in.
    @Test func aNameThatCannotBeStoredStillSignsIn() async {
        let r = repo(
            appleTokens: Tokens { _ in .token(idToken: "apple-id-token", fullName: "Sam Rivera") },
            engine: Engine(userStatus: 500)
        )
        #expect(await r.signInWithApple() == .success)
        #expect(await first(r) { $0.isSignedIn } == .signedIn(email: "sam@example.com", displayName: nil))
    }

    // Sign out and delete, signed in with Apple ---------------------------------------------------

    /// Sign out and delete do not depend on who issued the token. Google is still told to forget:
    /// it has nothing to forget, and saying so is harmless.
    @Test func signingOutAndDeletingWorkTheSameAfterAppleSignIn() async {
        let sessions = MemorySessionManager()
        let r = makeRepo(
            sent: sent, tokens: google, appleTokens: Tokens { _ in .token(idToken: "apple-id-token") },
            engine: Engine(), sessions: sessions, key: "publishable-key"
        )
        #expect(await r.signInWithApple() == .success)
        await r.signOut()
        #expect(await first(r) { $0 == .signedOut } != nil)
        #expect(sessions.loadSession() == nil)
        #expect(google.cleared == 1)

        #expect(await r.signInWithApple() == .success)
        #expect(await r.deleteAccount() == .success)
        #expect(await first(r) { $0 == .signedOut } != nil)
        #expect(sessions.loadSession() == nil)
        #expect(sent.value == [
            .token(provider: .apple, idToken: "apple-id-token", nonce: "raw-nonce"),
            .logout,
            .token(provider: .apple, idToken: "apple-id-token", nonce: "raw-nonce"),
            .rpc(function: "delete_my_account", bearer: "access-1"),
        ])
    }
}
