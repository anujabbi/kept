import Foundation
import KeptAccount
import os

// Helpers the two test targets share. Not a test target itself, so both can depend on it.

/// A value several tasks may change: counters and flags a test reads back.
package final class Box<Value: Sendable>: Sendable {
    private let lock: OSAllocatedUnfairLock<Value>

    package init(_ value: Value) {
        lock = OSAllocatedUnfairLock(initialState: value)
    }

    package var value: Value {
        get { lock.withLock { $0 } }
        set { lock.withLock { $0 = newValue } }
    }

    @discardableResult
    package func update<Result: Sendable>(_ change: @Sendable (inout Value) -> Result) -> Result {
        lock.withLock { change(&$0) }
    }
}

/// A token source from a closure, as the Kotlin tests write theirs as lambdas. Serves as Google's or Apple's.
package struct Tokens: GoogleIdTokenSource, AppleIdTokenSource {
    private let body: @Sendable (String) async -> IdTokenResult

    package init(_ body: @escaping @Sendable (String) async -> IdTokenResult) {
        self.body = body
    }

    package func idToken(_ hashedNonce: String) async -> IdTokenResult { await body(hashedNonce) }
}

/// A token source that counts how often Google was told to forget the account (#194, item 4).
package final class Forgetting: GoogleIdTokenSource {
    private let count = Box(0)

    package init() {}

    package var cleared: Int { count.value }

    package func idToken(_ hashedNonce: String) async -> IdTokenResult { .token(idToken: "google-id-token") }

    package func clear() async throws { count.update { $0 += 1 } }
}

/// The first account state that passes `test`, or nil when none does within five seconds.
package func first(_ r: any AccountRepository, where test: @escaping @Sendable (AccountState) -> Bool) async -> AccountState? {
    await withTaskGroup(of: AccountState?.self) { group in
        group.addTask {
            for await state in r.account() where test(state) { return state }
            return nil
        }
        group.addTask {
            try? await Task.sleep(for: .seconds(5))
            return nil
        }
        let found = await group.next() ?? nil
        group.cancelAll()
        return found
    }
}

/// Waits until the stored session has been read. Nil when that takes more than five seconds.
package func settled(_ r: any AccountRepository) async -> AccountState? {
    await first(r) { $0 != .restoring }
}

extension AccountState {
    package var isSignedIn: Bool {
        if case .signedIn = self { true } else { false }
    }
}

extension SignInResult {
    package var isFailed: Bool {
        if case .failed = self { true } else { false }
    }

    /// Whether this failure was read as a connection failure. Nil when it is no failure.
    package var offline: Bool? {
        if case .failed(_, let offline) = self { offline } else { nil }
    }
}

extension DeleteResult {
    package var isFailed: Bool {
        if case .failed = self { true } else { false }
    }

    /// Whether this failure was read as a connection failure. Nil when it is no failure.
    package var offline: Bool? {
        if case .failed(_, let offline) = self { offline } else { nil }
    }
}

extension IdTokenResult {
    package var isFailed: Bool {
        if case .failed = self { true } else { false }
    }
}
