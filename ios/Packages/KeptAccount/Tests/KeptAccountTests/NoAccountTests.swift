import KeptAccountTestSupport
import KeptCore
import Testing

@testable import KeptAccount

/// `NoAccount` is a test double on Android, with no tests of its own. Here a build with no
/// Supabase key runs on it, so what such a build shows is checked.
struct NoAccountTests {
    @Test func itIsSignedOutAndStaysSo() async {
        let r = NoAccount()
        #expect(r.current == .signedOut)
        #expect(await settled(r) == .signedOut)
        await r.signOut()
        #expect(r.current == .signedOut)
    }

    /// The line a keyless Android build shows: not the connection line, and not "cancelled".
    @Test func signInFailsWithTheUsualLine() async {
        let r = NoAccount()
        #expect(await r.signInWithGoogle() == .failed())
        #expect(await r.signInWithApple() == .failed())
        #expect(await r.signInWithGoogle().toUi() == SignInUi.error(message: "Couldn't sign in. Try again in a moment."))
        #expect(await r.signInWithApple().toUi() == SignInUi.error(message: "Couldn't sign in. Try again in a moment."))
    }

    @Test func deleteFails() async {
        let result = await NoAccount().deleteAccount()
        #expect(result == .failed())
        #expect(result.toUi() == DeleteUi.error(message: "Couldn't delete your account. Try again in a moment."))
    }
}
