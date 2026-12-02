// Port of core/data/account/CredentialManagerGoogleIdTokenSource.kt, on Google Sign-In for iOS.

#if os(iOS)
    import Foundation
    import GoogleSignIn
    import KeptAccount
    import UIKit

    /// Google's account sheet through Google Sign-In (#193). `clientID` is the iOS OAuth client;
    /// `serverClientID` is the OAuth web client Supabase checks the token's audience against.
    public struct GoogleSignInIdTokenSource: GoogleIdTokenSource {
        private let clientID: String?
        private let serverClientID: String

        public init(clientID: String?, serverClientID: String = AccountModule.googleWebClientID) {
            self.clientID = clientID?.trimmingCharacters(in: .whitespacesAndNewlines)
            self.serverClientID = serverClientID
        }

        /// Google Sign-In's sign-out call: the next sheet shows the chooser instead of signing straight back in.
        public func clear() async throws {
            await MainActor.run { GIDSignIn.sharedInstance.signOut() }
        }

        public func idToken(_ hashedNonce: String) async -> IdTokenResult {
            // Google Sign-In raises an exception, which ends the app, when it has no client id or
            // the app does not declare the client id's URL scheme. Both are failed here instead.
            guard let clientID, !clientID.isEmpty else {
                return .failed(cause: AccountFailure(message: "No Google iOS client id in this build"))
            }
            let scheme = AccountModule.googleURLScheme(clientID)
            guard Self.declaredURLSchemes().contains(scheme) else {
                return .failed(cause: AccountFailure(message: "Info.plist does not declare the URL scheme \(scheme)"))
            }
            switch await sheet(clientID: clientID, hashedNonce: hashedNonce) {
            case .token(let idToken):
                return .token(idToken: idToken)
            case .cancelled:
                // Offline the sheet cannot load and is closed by hand, so the phone's connection
                // decides whether a cancel reads as one.
                return IdTokenResult.whenCancelled(await Connectivity.isOnline())
            case .failed(let cause):
                return IdTokenResult.whenFailed(online: await Connectivity.isOnline(), cause: cause)
            }
        }

        private enum Outcome: Sendable {
            case token(String)
            case cancelled
            case failed(any Error)
        }

        @MainActor
        private func sheet(clientID: String, hashedNonce: String) async -> Outcome {
            guard let presenter = Presentation.viewController() else {
                return .failed(AccountFailure(message: "No window to show Google's sheet from"))
            }
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID, serverClientID: serverClientID)
            return await withCheckedContinuation { continuation in
                // Google answers on the main queue. The closure is not tied to the main actor
                // all the same, so an answer from elsewhere would be read, not trapped.
                GIDSignIn.sharedInstance.signIn(withPresenting: presenter, hint: nil, additionalScopes: nil, nonce: hashedNonce) { @Sendable result, error in
                    if let idToken = result?.user.idToken?.tokenString {
                        continuation.resume(returning: .token(idToken))
                    } else if let error = error as NSError?, error.domain == kGIDSignInErrorDomain, error.code == GIDSignInError.canceled.rawValue {
                        continuation.resume(returning: .cancelled)
                    } else {
                        continuation.resume(returning: .failed(error ?? AccountFailure(message: "Google gave no ID token")))
                    }
                }
            }
        }

        /// The URL schemes the app's Info.plist declares, in lower case, as Google Sign-In reads them.
        private static func declaredURLSchemes() -> [String] {
            let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
            return types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }.map { $0.lowercased() }
        }
    }
#endif
