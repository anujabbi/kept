// Port of core/data/account/AccountRepository.kt.

import CryptoKit
import Foundation
import KeptCore

/// Who is signed in (#193). An account is optional: `signedOut` is the normal state and every
/// screen works the same in it. `restoring` lasts only while a stored session is read on start,
/// so a signed-in user never sees "Sign in with Google" flash up.
public enum AccountState: Equatable, Sendable {
    case restoring
    case signedOut
    case signedIn(email: String?, displayName: String?)
}

/// How one sign-in attempt ended. The app stays usable, and signed out, on anything but `success`.
public enum SignInResult: Equatable, Sendable {
    case success
    /// The person closed the account sheet.
    case cancelled
    /// No network, no account on the device, a missing key, or the server said no. `offline` is
    /// true only when the cause is a connection failure (see `isConnectionFailure`).
    case failed(cause: (any Error)?, offline: Bool)

    /// A failure whose `offline` is read from its cause, as the Kotlin default argument does.
    public static func failed(cause: (any Error)? = nil) -> SignInResult {
        .failed(cause: cause, offline: isConnectionFailure(cause))
    }

    /// Whether a connection failure is anywhere in the first eight errors of the cause's chain.
    /// Kotlin asks for an `IOException`; here that is a `ConnectionFailure` or a URL loading error
    /// other than a cancelled request. The chain is `ConnectionFailure.cause`, else the error's
    /// `NSUnderlyingErrorKey`.
    public static func isConnectionFailure(_ cause: (any Error)?) -> Bool {
        var next = cause
        for _ in 0..<8 {
            guard let error = next else { return false }
            if error is ConnectionFailure { return true }
            let ns = error as NSError
            if ns.domain == NSURLErrorDomain, ns.code != NSURLErrorCancelled { return true }
            next = (error as? ConnectionFailure)?.cause ?? ns.userInfo[NSUnderlyingErrorKey] as? any Error
        }
        return false
    }

    /// Swift errors have no identity to compare, as a Kotlin `Throwable` has, so two failures are
    /// equal when they are offline alike and their causes read the same.
    public static func == (lhs: SignInResult, rhs: SignInResult) -> Bool {
        switch (lhs, rhs) {
        case (.success, .success), (.cancelled, .cancelled): true
        case let (.failed(l, lOffline), .failed(r, rOffline)): lOffline == rOffline && sameError(l, r)
        default: false
        }
    }
}

extension SignInResult {
    /// What a finished attempt leaves on screen: nothing after success, else one short line.
    public func toUi() -> SignInUi {
        switch self {
        case .success: .idle
        case .cancelled: SignInUi.failed(cancelled: true)
        case .failed(_, let offline): SignInUi.failed(cancelled: false, offline: offline)
        }
    }
}

/// How one delete attempt ended (#195). On `failed` the user is still signed in and nothing changed.
public enum DeleteResult: Equatable, Sendable {
    case success
    /// `offline` as in `SignInResult.failed`: true only for a connection failure.
    case failed(cause: (any Error)?, offline: Bool)

    /// A failure whose `offline` is read from its cause, as the Kotlin default argument does.
    public static func failed(cause: (any Error)? = nil) -> DeleteResult {
        .failed(cause: cause, offline: SignInResult.isConnectionFailure(cause))
    }

    /// Equal as two `SignInResult` failures are.
    public static func == (lhs: DeleteResult, rhs: DeleteResult) -> Bool {
        switch (lhs, rhs) {
        case (.success, .success): true
        case let (.failed(l, lOffline), .failed(r, rOffline)): lOffline == rOffline && sameError(l, r)
        default: false
        }
    }
}

extension DeleteResult {
    /// What a finished delete leaves on screen: the green line after success, else the red one.
    public func toUi() -> DeleteUi {
        switch self {
        case .success: .deleted
        case .failed(_, let offline): DeleteUi.failed(offline)
        }
    }
}

/// The account layer. Signing in touches nothing but the auth session: no habit, check-in, goal,
/// photo or setting is read or sent (#193, item 7). Signing out (#194) touches only the session too.
/// Deleting the account (#195) makes one server call, the `delete_my_account()` RPC, and then ends
/// the session on the phone; it never touches habit data either.
public protocol AccountRepository: Sendable {
    /// The account as it is now.
    var current: AccountState { get }

    /// The account as it is now, then every change to it, for as long as the stream is read.
    func account() -> AsyncStream<AccountState>

    /// Runs Google's account sheet, then opens a session. The sheet finds the window it is shown
    /// from by itself.
    func signInWithGoogle() async -> SignInResult

    /// Runs the Sign in with Apple sheet, then opens a session.
    func signInWithApple() async -> SignInResult

    /// Ends the session (#194). Always ends `AccountState.signedOut` on the phone, also offline or
    /// when the server fails, and never throws: a user must never be stuck signed in. Google is
    /// told to forget the choice, so the next sign-in shows the account chooser.
    func signOut() async

    /// Deletes the signed-in user's account on the server (#195), then, only if that succeeded,
    /// ends the session on the phone and tells Google to forget the choice, as `signOut` does.
    /// On failure the session and the Google choice are kept, so the user can try again. Never
    /// throws.
    func deleteAccount() async -> DeleteResult

    /// Forgets a session on the phone only, with no server call (#319): "Start fresh" after a
    /// backup brought back a sign-in. Never throws.
    func clearOnPhone() async
}

/// What the account sheet gave back.
public enum IdTokenResult: Equatable, Sendable {
    /// `fullName` is the name the sheet handed over beside the token. Apple does that, on a
    /// person's first sign-in only, and never puts the name in the token; Google leaves it nil.
    case token(idToken: String, fullName: String? = nil)
    case cancelled
    case failed(cause: (any Error)? = nil)

    /// Equal as two `SignInResult` failures are.
    public static func == (lhs: IdTokenResult, rhs: IdTokenResult) -> Bool {
        switch (lhs, rhs) {
        case let (.token(l, lName), .token(r, rName)): l == r && lName == rName
        case (.cancelled, .cancelled): true
        case let (.failed(l), .failed(r)): sameError(l, r)
        default: false
        }
    }
}

/// Gets a Google ID token for `hashedNonce` (the SHA-256 hex of the raw nonce the server is given).
/// On the device this is Google Sign-In; tests fake it.
public protocol GoogleIdTokenSource: Sendable {
    func idToken(_ hashedNonce: String) async -> IdTokenResult

    /// Forgets the account last chosen (#194), so the next `idToken` shows the chooser.
    func clear() async throws
}

extension GoogleIdTokenSource {
    public func clear() async throws {}
}

/// Gets an Apple ID token for `hashedNonce`, as `GoogleIdTokenSource` does for Google. On the
/// device this is the Sign in with Apple sheet; tests fake it. Apple keeps no choice to forget.
public protocol AppleIdTokenSource: Sendable {
    func idToken(_ hashedNonce: String) async -> IdTokenResult
}

/// The nonce pair for an ID-token sign-in: the provider signs the hash, Supabase checks the raw value against it.
public struct Nonce: Equatable, Sendable {
    public let raw: String
    public let hashed: String

    public init(raw: String, hashed: String) {
        self.raw = raw
        self.hashed = hashed
    }

    /// 32 bytes from the system's secure random source, as hex.
    public static func random() -> Nonce {
        var system = SystemRandomNumberGenerator()
        return random(&system)
    }

    public static func random(_ random: inout some RandomNumberGenerator) -> Nonce {
        let bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max, using: &random) }
        return of(hex(bytes))
    }

    public static func of(_ raw: String) -> Nonce {
        Nonce(raw: raw, hashed: hex(SHA256.hash(data: Data(raw.utf8))))
    }

    /// Two lower-case hex digits a byte, as Kotlin's `"%02x"`.
    private static func hex(_ bytes: some Sequence<UInt8>) -> String {
        bytes.map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined()
    }
}

/// A failed connection: what `IOException` is to the Android code. `SignInResult.isConnectionFailure`
/// reads one anywhere in a cause's chain as offline.
public struct ConnectionFailure: Error, Sendable, CustomStringConvertible {
    public let message: String
    public let cause: (any Error)?

    public init(message: String, cause: (any Error)? = nil) {
        self.message = message
        self.cause = cause
    }

    public var description: String { cause.map { "\(message): \($0)" } ?? message }
}

/// Something that should not happen in a working build, with a line that says what: a missing
/// key, a sheet with no window to show from. What `IllegalStateException` is to the Android code.
public struct AccountFailure: Error, Equatable, Sendable, CustomStringConvertible {
    public let message: String

    public init(message: String) {
        self.message = message
    }

    public var description: String { message }
}

/// Whether two causes read the same; both missing counts.
private func sameError(_ lhs: (any Error)?, _ rhs: (any Error)?) -> Bool {
    switch (lhs, rhs) {
    case (nil, nil): true
    case let (l?, r?): String(reflecting: l) == String(reflecting: r)
    default: false
    }
}
