import Auth
import Foundation
import KeptAccountTestSupport

/// The one RPC the app may call (#195).
let rpcPath = "/rest/v1/rpc/delete_my_account"

/// One request the SDK made, as the Kotlin tests' `Sent`.
struct Sent: Equatable, Sendable {
    let method: String
    let path: String
    let query: String
    let body: String
    let bearer: String?
    let apikey: String?

    init(_ request: URLRequest) {
        method = request.httpMethod ?? ""
        path = request.url?.path ?? ""
        query = request.url?.query ?? ""
        body = request.httpBody.map { String(decoding: $0, as: UTF8.self) } ?? ""
        bearer = request.value(forHTTPHeaderField: "Authorization")
        apikey = request.value(forHTTPHeaderField: "apikey")
    }
}

/// How the server answers, as the Kotlin tests' `engine(fail, status, rpc)`. `fail` and `status`
/// answer the auth calls. `rpc` answers `delete_my_account` (#195): it is given how many times
/// the RPC was called before this one, and returns a status or throws.
struct Engine: Sendable {
    var fail: (any Error)? = nil
    var status: Int = 200
    var rpc: @Sendable (Int) throws -> Int = { _ in 204 }
    /// The session a token call answers with.
    var session: @Sendable (Sent) -> String = { _ in sessionJson() }
    /// Runs before a request is answered; a test holds a request back with it.
    var before: @Sendable (Sent) async -> Void = { _ in }
}

/// The network the SDK is given instead of a URL session: it records every request and answers
/// from an `Engine`. Nothing leaves the Mac.
final class Network: Sendable {
    private let log = Box<[Sent]>([])
    private let engine: Engine

    init(_ engine: Engine = Engine()) {
        self.engine = engine
    }

    /// Every request made so far, in order.
    var sent: [Sent] { log.value }

    func fetch(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let r = Sent(request)
        let rpcsBefore = log.update { log in
            let before = log.count { $0.path == rpcPath }
            log.append(r)
            return before
        }
        await engine.before(r)
        func respond(_ status: Int, _ body: String) throws -> (Data, URLResponse) {
            guard let url = request.url,
                let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])
            else { throw URLError(.badURL) }
            return (Data(body.utf8), response)
        }
        if r.path == rpcPath {
            let code = try engine.rpc(rpcsBefore)
            return try code < 300 ? respond(code, "") : respond(code, #"{"code":"XX000","message":"boom"}"#)
        }
        if let fail = engine.fail { throw fail }
        if r.path == "/auth/v1/logout", engine.status == 200 { return try respond(204, "") }
        if engine.status != 200 { return try respond(engine.status, #"{"error_code":"bad_jwt","msg":"Bad ID token"}"#) }
        if r.path == "/auth/v1/user" { return try respond(200, userJson(fullName: storedName(in: r.body))) }
        return try respond(200, engine.session(r))
    }

    /// The name a `PUT /auth/v1/user` asks to store: `{"data":{"full_name":"…"}}`.
    private func storedName(in body: String) -> String? {
        let json = try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any]
        return (json?["data"] as? [String: Any])?["full_name"] as? String
    }
}

/// A user as the auth server sends one. The Kotlin tests' user, with the id a UUID, as it really is.
func userJson(fullName: String? = "Sam Rivera", nameKey: String = "full_name") -> String {
    let name = fullName.map { #""\#(nameKey)":"\#($0)","# } ?? ""
    return """
        {"id":"7d3c0a52-6a1f-4c0e-9a57-0f1f6f0b2a11","aud":"authenticated","email":"sam@example.com",
         "created_at":"2026-11-01T09:00:00.000Z","updated_at":"2026-11-01T09:00:00.000Z",
         "user_metadata":{\(name)"email":"sam@example.com"}}
        """
}

/// A session as the auth server sends one: the Kotlin tests' `sessionJson`, plus when it expires.
func sessionJson(
    access: String = "access-1",
    refresh: String = "refresh-1",
    expiresIn: TimeInterval = 3600,
    fullName: String? = "Sam Rivera",
    nameKey: String = "full_name"
) -> String {
    """
    {"access_token":"\(access)","token_type":"bearer","expires_in":3600,"expires_at":\(Int(Date().timeIntervalSince1970 + expiresIn)),
     "refresh_token":"\(refresh)","user":\(userJson(fullName: fullName, nameKey: nameKey))}
    """
}

/// The session store the SDK is given instead of the Keychain: what supabase-kt's
/// `MemorySessionManager` is to the Kotlin tests. Like the Keychain, it refuses to remove what
/// is not there.
final class MemoryStorage: AuthLocalStorage {
    struct NothingStored: Error {}

    private let items = Box<[String: Data]>([:])

    func store(key: String, value: Data) throws {
        items.update { $0[key] = value }
    }

    func retrieve(key: String) throws -> Data? {
        items.value[key]
    }

    func remove(key: String) throws {
        let removed = items.update { $0.removeValue(forKey: key) != nil }
        if !removed { throw NothingStored() }
    }

    /// Where the SDK keeps the session of the tests' project, `https://project-ref.supabase.invalid`.
    static let sessionKey = "sb-project-ref-auth-token"

    /// The stored session, as the SDK wrote it; nil when the phone is signed out.
    func loadSession() -> Session? {
        items.value[Self.sessionKey].flatMap { try? JSONDecoder().decode(Session.self, from: $0) }
    }

    /// Whether anything at all is stored.
    var isEmpty: Bool { items.value.isEmpty }
}

/// Waits, for up to five seconds, until `condition` holds; says whether it came to.
func eventually(_ condition: @Sendable () -> Bool) async -> Bool {
    for _ in 0..<500 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}

/// Something a test opens once: a request held behind it waits until then.
final class Gate: Sendable {
    private let state = Box<(open: Bool, waiting: [CheckedContinuation<Void, Never>])>((false, []))

    func open() {
        let waiting = state.update { state in
            state.open = true
            defer { state.waiting = [] }
            return state.waiting
        }
        for continuation in waiting { continuation.resume() }
    }

    func wait() async {
        await withCheckedContinuation { continuation in
            let isOpen = state.update { state in
                if !state.open { state.waiting.append(continuation) }
                return state.open
            }
            if isOpen { continuation.resume() }
        }
    }
}
