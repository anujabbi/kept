// Port of core/di/AccountModule.kt.

import Foundation
import KeptAccount
import os

#if os(iOS)
    import GoogleSignIn
#endif

/// The optional account (#193): one Supabase client, auth only, built from the app's config values.
public enum AccountModule {
    /// The Google OAuth web client Supabase verifies ID tokens against. Public by design.
    public static let googleWebClientID = "879061011325-jn85hk51r5kr20daf7of0aus8lqfcd25.apps.googleusercontent.com"

    #if os(iOS)
        /// The app's account layer, made once at launch. A blank Supabase URL or key gives
        /// `NoAccount`: signed out, and sign-in fails with the usual line, as a keyless Android
        /// build does. A blank Google client id leaves Apple working and fails only Google's
        /// sign-in, without showing a sheet.
        public static func accountRepository(
            supabaseURL: String?,
            supabasePublishableKey: String?,
            googleIOSClientID: String?
        ) -> any AccountRepository {
            accountRepository(
                client: SupabaseClients.create(url: supabaseURL ?? "", key: supabasePublishableKey ?? ""),
                tokens: GoogleSignInIdTokenSource(clientID: googleIOSClientID, serverClientID: googleWebClientID),
                appleTokens: AuthenticationServicesAppleIdTokenSource()
            )
        }

        /// Hands Google's sign-in redirect to its SDK. The app calls this from `onOpenURL` with
        /// every URL it is opened with; true means the URL was Google's and is dealt with.
        @MainActor
        public static func handle(_ url: URL) -> Bool {
            GIDSignIn.sharedInstance.handle(url)
        }
    #endif

    /// No client, no account: `NoAccount` rather than a repository that can only fail.
    package static func accountRepository(
        client: (any SupabaseAccountClient)?,
        tokens: any GoogleIdTokenSource,
        appleTokens: any AppleIdTokenSource
    ) -> any AccountRepository {
        guard let client else {
            Logger(subsystem: "com.zenai.kept.ios", category: "KeptAccount").info("No Supabase key in this build; the account is off")
            return NoAccount()
        }
        return SupabaseAccountRepository(client: client, tokens: tokens, appleTokens: appleTokens)
    }

    /// The URL scheme Google redirects to: the client id with its dot-separated parts reversed,
    /// in lower case. The app must declare it in Info.plist.
    package static func googleURLScheme(_ clientID: String) -> String {
        clientID.split(separator: ".", omittingEmptySubsequences: false).reversed().joined(separator: ".").lowercased()
    }
}
