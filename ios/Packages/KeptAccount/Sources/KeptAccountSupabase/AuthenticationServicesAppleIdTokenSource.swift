#if os(iOS)
    import AuthenticationServices
    import Foundation
    import KeptAccount
    import UIKit

    /// The Sign in with Apple sheet. It asks for the name and the email; Apple signs the hashed
    /// nonce into the ID token, and hands the name over beside the token on a person's first
    /// sign-in only.
    public struct AuthenticationServicesAppleIdTokenSource: AppleIdTokenSource {
        public init() {}

        public func idToken(_ hashedNonce: String) async -> IdTokenResult {
            switch await AppleSheet.run(hashedNonce) {
            case .token(let idToken, let fullName):
                return .token(idToken: idToken, fullName: fullName)
            case .cancelled:
                return IdTokenResult.whenCancelled(await Connectivity.isOnline())
            case .failed(let cause):
                return IdTokenResult.whenFailed(online: await Connectivity.isOnline(), cause: cause)
            }
        }
    }

    private enum AppleOutcome: Sendable {
        case token(String, fullName: String?)
        case cancelled
        case failed(any Error)
    }

    /// One run of the sheet: the controller's delegate and the window it is shown in.
    @MainActor
    private final class AppleSheet: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
        private let window: UIWindow
        private var continuation: CheckedContinuation<AppleOutcome, Never>?
        /// The controller holds its delegate weakly, so the run keeps itself until it has an answer.
        private var running: AppleSheet?

        private init(window: UIWindow) {
            self.window = window
        }

        static func run(_ hashedNonce: String) async -> AppleOutcome {
            guard let window = Presentation.window() else {
                return .failed(AccountFailure(message: "No window to show Apple's sheet from"))
            }
            let sheet = AppleSheet(window: window)
            return await withCheckedContinuation { continuation in
                sheet.start(hashedNonce, continuation)
            }
        }

        private func start(_ hashedNonce: String, _ continuation: CheckedContinuation<AppleOutcome, Never>) {
            self.continuation = continuation
            running = self
            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.requestedScopes = [.fullName, .email]
            request.nonce = hashedNonce
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }

        private func finish(_ outcome: AppleOutcome) {
            continuation?.resume(returning: outcome)
            continuation = nil
            running = nil
        }

        func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                let idToken = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) })
            else {
                finish(.failed(AccountFailure(message: "Apple gave no ID token")))
                return
            }
            finish(.token(idToken, fullName: AppleName.full(credential.fullName)))
        }

        func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error) {
            let error = error as NSError
            if error.domain == ASAuthorizationError.errorDomain, error.code == ASAuthorizationError.Code.canceled.rawValue {
                finish(.cancelled)
            } else {
                finish(.failed(error))
            }
        }

        func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
            window
        }
    }
#endif
