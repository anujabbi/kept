// Port of core/domain/AccountCopy.kt.

/// Sign in with Google copy (#193; no mockup, recorded in DECISIONS.md). The account is optional,
/// so every line says what stays the same: habits never leave the phone.
public enum AccountCopy {
    /// Google's own wording for the button, also the step title and the Settings row.
    public static let signIn = "Sign in with Google"
    public static let signingIn = "Signing in…"

    // Onboarding step 1, right after the welcome screen
    public static let stepTitle = signIn
    public static let stepLine = "It's optional. Skip it and KEPT works exactly the same."
    public static let factAccountBold = "Your KEPT account"
    public static let factAccount = " uses your Google name and email. Nothing else."
    public static let factPhoneBold = "Habits stay on this phone."
    public static let factPhone = " Check-ins, photos, goals and your lock never leave it."
    public static let signedInAs = "Signed in as"

    // Settings
    public static let group = "Account"
    public static let rowHint = "Optional. Your habits stay on this phone."

    // Settings, signed in (#194)
    /// The account row's title when Google gave neither a name nor an email.
    public static let signedIn = "Signed in"
    public static let signOut = "Sign out"
    public static let signingOut = "Signing out…"
    public static let signOutHint = "Your habits stay on this phone."

    // "Sign out?" (owner decision 2026-11-27)
    public static let signOutTitle = "Sign out?"
    public static let signOutBody = "Your habits, check-ins and progress stay on this phone."
    public static let cancel = "Cancel"

    // Delete account (#195): the row, its confirm, and the one line each outcome leaves.
    public static let delete = "Delete account"
    public static let deleting = "Deleting account…"
    public static let deleteHint = "Erases your name and email from our server."
    public static let deleteTitle = "Delete your account?"
    public static let deleteBody = "This permanently deletes your KEPT account, your Google name and email, from our server. It can't be undone."
    /// Shown in bold, so the reassurance is not missed.
    public static let deleteKeepBold = "Your habits, check-ins and progress stay on this phone."
    public static let deleteKeep = " You can keep using KEPT signed out."
    public static let deleteFailedOffline = "Couldn't delete your account. Check your connection and try again."
    public static let deleteFailed = "Couldn't delete your account. Try again in a moment."
    public static let deleted = "Your account was deleted. Your habits are still here."

    // Errors: one short line, and the app stays usable and signed out. "Check your connection"
    // only when the connection is what failed.
    public static let cancelled = "Sign-in cancelled."
    public static let failedOffline = "Couldn't sign in. Check your connection and try again."
    public static let failed = "Couldn't sign in. Try again in a moment."

    public static func signedInAs(_ who: String) -> String { "\(signedInAs) \(who)" }

    /// The account row's title: the name, else the email, else "Signed in" (#194).
    public static func accountTitle(name: String?, email: String?) -> String {
        notBlank(name) ?? notBlank(email) ?? signedIn
    }

    /// The line under it: the email, only when the name is the title.
    public static func accountLine(name: String?, email: String?) -> String? {
        notBlank(name) == nil ? nil : notBlank(email)
    }

    /// The text, unless it is missing, empty or only white space.
    private static func notBlank(_ text: String?) -> String? {
        guard let text, !text.allSatisfy(\.isWhitespace) else { return nil }
        return text
    }
}

/// Where a sign-in attempt is, as a screen shows it.
public enum SignInUi: Equatable, Sendable {
    case idle
    case busy
    case error(message: String)

    /// The line an attempt that did not sign in leaves on screen.
    public static func failed(cancelled: Bool, offline: Bool = false) -> SignInUi {
        if cancelled { return .error(message: AccountCopy.cancelled) }
        return .error(message: offline ? AccountCopy.failedOffline : AccountCopy.failed)
    }
}

/// Where a delete is (#195), as Settings shows it: the row's busy title, or the line under the group.
public enum DeleteUi: Equatable, Sendable {
    case idle
    case busy
    /// Still signed in; the red line under the group.
    case error(message: String)
    /// Signed out by the delete; the green line under "Sign in with Google" until the tab is left.
    case deleted

    public static func failed(_ offline: Bool) -> DeleteUi {
        .error(message: offline ? AccountCopy.deleteFailedOffline : AccountCopy.deleteFailed)
    }
}
