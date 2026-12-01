import Testing
@testable import KeptCore

/// `AccountCopy` has no test class of its own on Android (the screens' tests cover it); these pin
/// the copy and the two rules that pick the account row's lines.
struct AccountCopyTests {
    @Test func theCopyIsTheAndroidCopy() {
        #expect(AccountCopy.signIn == "Sign in with Google")
        #expect(AccountCopy.signingIn == "Signing in\u{2026}")
        #expect(AccountCopy.stepTitle == AccountCopy.signIn)
        #expect(AccountCopy.stepLine == "It's optional. Skip it and KEPT works exactly the same.")
        #expect(AccountCopy.signingOut == "Signing out\u{2026}")
        #expect(AccountCopy.signedInAs("ada@example.com") == "Signed in as ada@example.com")
    }

    @Test func theAccountRowShowsTheNameElseTheEmailElseSignedIn() {
        #expect(AccountCopy.accountTitle(name: "Ada", email: "ada@example.com") == "Ada")
        #expect(AccountCopy.accountTitle(name: " ", email: "ada@example.com") == "ada@example.com")
        #expect(AccountCopy.accountTitle(name: nil, email: "ada@example.com") == "ada@example.com")
        #expect(AccountCopy.accountTitle(name: nil, email: "") == "Signed in")
        #expect(AccountCopy.accountTitle(name: "", email: nil) == "Signed in")
    }

    @Test func theEmailIsTheSecondLineOnlyUnderAName() {
        #expect(AccountCopy.accountLine(name: "Ada", email: "ada@example.com") == "ada@example.com")
        #expect(AccountCopy.accountLine(name: nil, email: "ada@example.com") == nil)
        #expect(AccountCopy.accountLine(name: "  ", email: "ada@example.com") == nil)
        #expect(AccountCopy.accountLine(name: "Ada", email: " ") == nil)
        #expect(AccountCopy.accountLine(name: "Ada", email: nil) == nil)
    }

    @Test func aFailedSignInLeavesOneLine() {
        #expect(SignInUi.failed(cancelled: true) == .error(message: "Sign-in cancelled."))
        #expect(SignInUi.failed(cancelled: true, offline: true) == .error(message: "Sign-in cancelled."))
        #expect(SignInUi.failed(cancelled: false, offline: true) == .error(message: "Couldn't sign in. Check your connection and try again."))
        #expect(SignInUi.failed(cancelled: false) == .error(message: "Couldn't sign in. Try again in a moment."))
    }
}
