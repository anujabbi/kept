// Port of core/data/account/NoAccount.kt (a test double on Android; here also what a build with
// no Supabase key gets, and what previews use).

/// The account layer that does not sign in: always signed out, and sign-in fails (#193).
public struct NoAccount: AccountRepository {
    public init() {}

    public var current: AccountState { .signedOut }

    public func account() -> AsyncStream<AccountState> {
        MutableStateFlow(AccountState.signedOut).stream()
    }

    public func signInWithGoogle() async -> SignInResult { .failed() }
    public func signInWithApple() async -> SignInResult { .failed() }
    public func signOut() async {}
    public func deleteAccount() async -> DeleteResult { .failed() }
    public func clearOnPhone() async {}
}
