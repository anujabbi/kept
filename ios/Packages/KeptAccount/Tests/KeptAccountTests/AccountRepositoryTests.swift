import Foundation
import KeptAccountTestSupport
import KeptCore
import Testing

@testable import KeptAccount

/// The pieces of `AccountRepository.kt` that the Android suite checks only through a screen: the
/// nonce, what a result leaves on screen, and how results compare.
struct AccountRepositoryTests {
    @Test func aNonceIsThirtyTwoRandomBytesInHexAndItsSha256() {
        let n = Nonce.random()
        #expect(n.raw.count == 64)
        #expect(n.raw.allSatisfy { "0123456789abcdef".contains($0) })
        #expect(n == Nonce.of(n.raw))
        #expect(n != Nonce.random())
        // SHA-256 test vectors (FIPS 180-2): "abc" and the empty string.
        #expect(Nonce.of("abc").hashed == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(Nonce.of("").hashed == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    }

    /// A generator that always answers zero gives the all-zero nonce: the bytes come from the generator asked.
    @Test func aNonceUsesTheGeneratorItIsGiven() {
        struct Zero: RandomNumberGenerator {
            mutating func next() -> UInt64 { 0 }
        }
        var zero = Zero()
        #expect(Nonce.random(&zero).raw == String(repeating: "0", count: 64))
    }

    @Test func aSignInResultLeavesNothingOrOneOfThreeLines() {
        #expect(SignInResult.success.toUi() == .idle)
        #expect(SignInResult.cancelled.toUi() == .error(message: "Sign-in cancelled."))
        #expect(SignInResult.failed(cause: URLError(.notConnectedToInternet)).toUi() == .error(message: "Couldn't sign in. Check your connection and try again."))
        #expect(SignInResult.failed(cause: AccountFailure(message: "refused")).toUi() == .error(message: "Couldn't sign in. Try again in a moment."))
        #expect(SignInResult.failed().toUi() == .error(message: "Couldn't sign in. Try again in a moment."))
    }

    @Test func aDeleteResultLeavesTheGreenLineOrOneOfTwoRedOnes() {
        #expect(DeleteResult.success.toUi() == .deleted)
        #expect(DeleteResult.failed(cause: URLError(.timedOut)).toUi() == .error(message: "Couldn't delete your account. Check your connection and try again."))
        #expect(DeleteResult.failed().toUi() == .error(message: "Couldn't delete your account. Try again in a moment."))
    }

    /// The chain is followed eight errors deep and no further, as on Android.
    @Test func aConnectionFailureIsFoundEightDeepAndNoDeeper() {
        func wrapped(_ depth: Int) -> any Error {
            (0..<depth).reduce(URLError(.timedOut) as any Error) { inner, _ in
                NSError(domain: "wrapped", code: 1, userInfo: [NSUnderlyingErrorKey: inner])
            }
        }
        #expect(SignInResult.isConnectionFailure(wrapped(7)))
        #expect(!SignInResult.isConnectionFailure(wrapped(8)))
    }

    @Test func resultsCompareByKindOfflineAndCause() {
        #expect(SignInResult.failed() == SignInResult.failed(cause: nil, offline: false))
        #expect(SignInResult.failed() != SignInResult.failed(cause: nil, offline: true))
        #expect(SignInResult.failed(cause: AccountFailure(message: "a")) == .failed(cause: AccountFailure(message: "a")))
        #expect(SignInResult.failed(cause: AccountFailure(message: "a")) != .failed(cause: AccountFailure(message: "b")))
        #expect(SignInResult.failed() != .cancelled)
        #expect(DeleteResult.failed() != .success)
        #expect(IdTokenResult.token(idToken: "t") == .token(idToken: "t", fullName: nil))
        #expect(IdTokenResult.token(idToken: "t") != .token(idToken: "t", fullName: "Sam"))
        #expect(IdTokenResult.failed() == .failed(cause: nil))
    }

    /// A state is told once, at once, and again only when it changes.
    @Test func aFollowerGetsTheValueNowThenEachChange() async {
        let flow = MutableStateFlow(1)
        var seen = flow.stream().makeAsyncIterator()
        #expect(await seen.next() == 1)
        flow.value = 1
        flow.value = 2
        #expect(await seen.next() == 2)
        #expect(flow.value == 2)
    }
}

/// `AccountCopy` is in KeptCore; its three functions are checked here, beside what calls them.
struct AccountCopyTests {
    @Test func theTitleIsTheNameElseTheEmailElseSignedIn() {
        #expect(AccountCopy.accountTitle(name: "Sam Rivera", email: "sam@example.com") == "Sam Rivera")
        #expect(AccountCopy.accountTitle(name: nil, email: "sam@example.com") == "sam@example.com")
        #expect(AccountCopy.accountTitle(name: " ", email: "sam@example.com") == "sam@example.com")
        #expect(AccountCopy.accountTitle(name: nil, email: nil) == "Signed in")
        #expect(AccountCopy.accountTitle(name: "", email: " ") == "Signed in")
    }

    @Test func theLineIsTheEmailOnlyWhenTheNameIsTheTitle() {
        #expect(AccountCopy.accountLine(name: "Sam Rivera", email: "sam@example.com") == "sam@example.com")
        #expect(AccountCopy.accountLine(name: nil, email: "sam@example.com") == nil)
        #expect(AccountCopy.accountLine(name: " ", email: "sam@example.com") == nil)
        #expect(AccountCopy.accountLine(name: "Sam Rivera", email: nil) == nil)
        #expect(AccountCopy.accountLine(name: "Sam Rivera", email: "") == nil)
    }

    @Test func signedInAsNamesWho() {
        #expect(AccountCopy.signedInAs("Sam Rivera") == "Signed in as Sam Rivera")
        #expect(AccountCopy.signedInAs == "Signed in as")
        #expect(AccountCopy.stepTitle == "Sign in with Google")
    }
}
