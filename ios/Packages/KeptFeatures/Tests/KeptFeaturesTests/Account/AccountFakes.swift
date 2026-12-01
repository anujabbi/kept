import Foundation
import KeptAccount
import os
import SQLite3

// What the three account tests that need the habit store use: the small part of KeptAccount's own
// test fakes (`Tests/KeptAccountTests/Support/Fakes.swift` and `Tests/KeptAccountTestSupport`),
// copied because that package's test support is not a product, and a way to read the store's
// file without going through the data layer.

/// One call that would leave the phone, as the Kotlin tests' mock engine records requests.
enum AccountCall: Equatable, Sendable {
    /// `POST /auth/v1/token?grant_type=id_token`
    case token
    /// `POST /auth/v1/logout`
    case logout
    /// `PUT /auth/v1/user`
    case user
    /// `POST /rest/v1/rpc/<function>`
    case rpc(function: String)

    /// Whether the call goes to the auth server (`/auth/v1/`).
    var isAuth: Bool {
        if case .rpc = self { false } else { true }
    }
}

/// `SupabaseAccountClient` with the server and the stored session faked. It behaves as the SDK
/// does: the stored session is read a moment after the start, and a sign-out ends it.
final class FakeSupabase: SupabaseAccountClient {
    /// The user in the Kotlin tests' `sessionJson`.
    static let sam = SessionUser(email: "sam@example.com", userMetadata: ["full_name": "Sam Rivera", "email": "sam@example.com"])

    private struct State {
        var session: SessionUser?
        var status = SessionStatus.initializing
        var sent: [AccountCall] = []
        var followers: [UUID: AsyncStream<SessionStatus>.Continuation] = [:]
    }

    private let state: OSAllocatedUnfairLock<State>
    /// The status of the `delete_my_account` call, as the Kotlin tests' `engine(rpc = …)`.
    private let rpcStatus: Int

    /// `stored` is the session a signed-in phone starts with, the Kotlin tests' `stored()`.
    init(stored: SessionUser? = nil, rpcStatus: Int = 204) {
        state = OSAllocatedUnfairLock(initialState: State(session: stored))
        self.rpcStatus = rpcStatus
        Task { [self] in readSession() }
    }

    var sent: [AccountCall] { state.withLock { $0.sent } }

    /// Reads the stored session into the status and tells whoever follows it.
    private func readSession() {
        state.withLock { state in
            let status: SessionStatus = state.session.map { .authenticated($0) } ?? .notAuthenticated
            guard status != state.status else { return }
            state.status = status
            for follower in state.followers.values { follower.yield(status) }
        }
    }

    var sessionStatus: SessionStatus { state.withLock { $0.status } }

    func sessionStatusChanges() -> AsyncStream<SessionStatus> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(of: SessionStatus.self, bufferingPolicy: .bufferingNewest(1))
        continuation.onTermination = { [state] _ in state.withLock { _ = $0.followers.removeValue(forKey: id) } }
        state.withLock { state in
            state.followers[id] = continuation
            continuation.yield(state.status)
        }
        return stream
    }

    func signInWithIdToken(provider: IdTokenProvider, idToken: String, nonce: String) async throws -> SessionUser {
        state.withLock { state in
            state.sent.append(.token)
            state.session = Self.sam
        }
        readSession()
        return Self.sam
    }

    func signOut() async throws {
        state.withLock { state in
            if state.session != nil { state.sent.append(.logout) }
            state.session = nil
        }
        readSession()
    }

    func clearSession() async throws {
        state.withLock { $0.session = nil }
        readSession()
    }

    func rpc(_ function: String) async throws {
        state.withLock { $0.sent.append(.rpc(function: function)) }
        if rpcStatus >= 300 { throw ServerError(status: rpcStatus) }
    }

    func updateUser(fullName: String) async throws {
        state.withLock { $0.sent.append(.user) }
    }
}

/// A status the server answered with that is not a success.
struct ServerError: Error, Equatable {
    let status: Int
}

/// Google's account sheet, answering with a token at once.
struct GoogleToken: GoogleIdTokenSource {
    func idToken(_ hashedNonce: String) async -> IdTokenResult { .token(idToken: "google-id-token") }
}

/// Apple's sheet, which these tests never open.
struct NoAppleSheet: AppleIdTokenSource {
    func idToken(_ hashedNonce: String) async -> IdTokenResult { .cancelled }
}

/// The first account state that passes `test`, or nil when none does within five seconds.
func firstAccountState(_ r: any AccountRepository, where test: @escaping @Sendable (AccountState) -> Bool) async -> AccountState? {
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

/// Every row of each of `tables` in the SQLite file at `url`, each row as its columns' text joined
/// with `|` (nothing for a null), read by SQLite itself on a connection of its own: what the
/// Kotlin tests read through `db.openHelper.readableDatabase`.
func storedRows(at url: URL, tables: [String]) throws -> [String: [String]] {
    struct Unreadable: Error {
        var what: String
    }
    var connection: OpaquePointer?
    guard sqlite3_open_v2(url.path, &connection, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
        sqlite3_close(connection)
        throw Unreadable(what: url.path)
    }
    defer { sqlite3_close(connection) }
    var rows: [String: [String]] = [:]
    for table in tables {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(connection, "SELECT * FROM \(table) ORDER BY rowid", -1, &statement, nil) == SQLITE_OK else {
            throw Unreadable(what: table)
        }
        defer { sqlite3_finalize(statement) }
        var read: [String] = []
        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_DONE { break }
            guard step == SQLITE_ROW else { throw Unreadable(what: table) }
            let columns = (0..<sqlite3_column_count(statement)).map { column -> String in
                sqlite3_column_text(statement, column).map { String(cString: $0) } ?? ""
            }
            read.append(columns.joined(separator: "|"))
        }
        rows[table] = read
    }
    return rows
}
