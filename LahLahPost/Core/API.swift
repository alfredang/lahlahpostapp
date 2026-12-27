import Foundation

enum APIError: LocalizedError, Equatable {
    case signedOut
    case message(String)
    case offline

    var errorDescription: String? {
        switch self {
        case .signedOut: "Please sign in again."
        case .message(let m): m
        case .offline: "Can't reach LahLah Post. Check your connection and try again."
        }
    }
}

struct API: Sendable {
    let store = SessionStore()
    private let session: URLSession

    init() {
        let c = URLSessionConfiguration.ephemeral
        // The session lives in the Keychain, not in a cookie file.
        c.httpShouldSetCookies = false
        c.httpCookieAcceptPolicy = .never
        c.timeoutIntervalForRequest = 90
        #if DEBUG
        if DemoServer.isOn { c.protocolClasses = [DemoServer.self] }
        #endif
        session = URLSession(configuration: c)
    }

    // MARK: Sign in

    func requestCode(email: String) async throws { _ = try await call("POST", "/api/auth/request-otp", json: ["email": email]) }
    func verify(email: String, code: String) async throws { _ = try await call("POST", "/api/auth/verify-otp", json: ["email": email, "code": code]) }
    func logIn(email: String, password: String) async throws { _ = try await call("POST", "/api/auth/login", json: ["email": email, "password": password]) }

    // MARK: Account

    func account() async throws -> AccountInfo { try decode(try await call("GET", "/api/internal/profiles")) }
    func createProfile(_ name: String) async throws { _ = try await call("POST", "/api/internal/profiles", json: ["name": name]) }
    func disconnect(channel id: String) async throws { _ = try await call("DELETE", "/api/internal/social-accounts", query: ["id": id]) }
    /// Finishes a Facebook connection by saying which Page to post to.
    func choosePage(channel id: String, page: String) async throws { _ = try await call("PATCH", "/api/internal/social-accounts", json: ["id": id, "pageId": page]) }
    func deleteAccount() async throws { _ = try await call("DELETE", "/api/internal/account") }

    func connectURL(_ n: Network, profile: Profile) async throws -> URL {
        struct R: Decodable { let token: String }
        let r: R = try decode(try await call("POST", "/api/internal/share-link", json: ["username": profile.name]))
        return url("/api/auth/\(n.rawValue)", ["connect_token": r.token, "app": "1"])
    }

    func tiktokCreator(profileId: String) async throws -> TikTokCreator {
        struct R: Decodable { let creator: TikTokCreator }
        let r: R = try decode(try await call("GET", "/api/internal/tiktok/creator", query: ["profileId": profileId]))
        return r.creator
    }

    // MARK: Posting

    func write(topic: String, networks: [Network]) async throws -> WrittenCopy {
        try decode(try await call("POST", "/api/internal/copy", json: ["topic": topic, "networks": networks.map(\.rawValue)]))
    }

    /// A post for each network, and an idea for the image.
    func writeSocial(topic: String) async throws -> WrittenPosts { try decode(try await call("POST", "/api/internal/social-copy", json: ["topic": topic])) }

    /// Whether the server can make images.
    func imagesReady() async throws -> Bool {
        struct R: Decodable { let ready: Bool }
        let r: R = try decode(try await call("GET", "/api/internal/image"))
        return r.ready
    }

    func makeImage(_ prompt: String) async throws -> MadeImage {
        try decode(try await call("POST", "/api/internal/image", json: ["prompt": prompt], timeout: 120))
    }

    /// A file behind one of the server's signed links.
    func file(_ link: String) async throws -> Data {
        guard let u = URL(string: link, relativeTo: Config.server) else { throw APIError.message("That file's link doesn't work.") }
        return try await perform { try await session.data(for: URLRequest(url: u)) }
    }

    func uploadPhoto(_ jpeg: Data) async throws -> StoredMedia {
        struct R: Decodable { let media: StoredMedia }
        var req = request("POST", "/api/internal/media/stream", ["name": "photo.jpg"])
        req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        let r: R = try decode(try await perform { [req] in try await session.upload(for: req, from: jpeg) })
        return r.media
    }

    func upload(_ file: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> StoredMedia {
        struct R: Decodable { let media: StoredMedia }
        var req = request("POST", "/api/internal/media/stream", ["name": file.lastPathComponent])
        req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 3600
        let r: R = try decode(try await perform { try await session.upload(for: req, fromFile: file, delegate: UploadProgress(progress)) })
        return r.media
    }

    /// Returns the new post's request id.
    func create(_ fields: [String: String]) async throws -> String {
        struct R: Decodable { let requestId: String }
        let boundary = "lahlah-\(UUID().uuidString)"
        var body = Data()
        for (k, v) in fields { body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(k)\"\r\n\r\n\(v)\r\n".utf8)) }
        body.append(Data("--\(boundary)--\r\n".utf8))
        var req = request("POST", "/api/internal/posts")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        let r: R = try decode(try await perform { [body, req] in try await session.upload(for: req, from: body) })
        return r.requestId
    }

    func posts() async throws -> [Post] {
        struct R: Decodable { let posts: [Post] }
        let r: R = try decode(try await call("GET", "/api/internal/posts"))
        return r.posts
    }
    func post(_ requestId: String) async throws -> Post {
        struct R: Decodable { let post: Post }
        let r: R = try decode(try await call("GET", "/api/internal/posts", query: ["requestId": requestId]))
        return r.post
    }
    func publishNow(_ requestId: String) async throws { try await act("publish-now", requestId) }
    func retry(_ requestId: String) async throws { try await act("retry", requestId) }
    func delete(_ requestId: String) async throws { _ = try await call("DELETE", "/api/internal/posts", query: ["requestId": requestId]) }

    private func act(_ action: String, _ requestId: String) async throws {
        _ = try await call("PATCH", "/api/internal/posts", json: ["requestId": requestId, "action": action, "background": true])
    }

    // MARK: Plumbing

    private func url(_ path: String, _ query: [String: String] = [:]) -> URL {
        var c = URLComponents(url: Config.server.appending(path: path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty {
            c.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
            // URLComponents leaves "+" alone, which a server reads as a space.
            c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        return c.url!
    }

    private func request(_ method: String, _ path: String, _ query: [String: String] = [:]) -> URLRequest {
        var r = URLRequest(url: url(path, query))
        r.httpMethod = method
        if let t = store.token { r.setValue("sp_session=\(t)", forHTTPHeaderField: "Cookie") }
        return r
    }

    private func call(_ method: String, _ path: String, query: [String: String] = [:], json: [String: Any]? = nil, timeout: TimeInterval? = nil) async throws -> Data {
        var r = request(method, path, query)
        if let timeout { r.timeoutInterval = timeout }
        if let json {
            r.httpBody = try JSONSerialization.data(withJSONObject: json)
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let isSignIn = path.hasPrefix("/api/auth/")
        return try await perform(isSignIn: isSignIn) { [r] in try await session.data(for: r) }
    }

    private func perform(isSignIn: Bool = false, _ send: () async throws -> (Data, URLResponse)) async throws -> Data {
        let data: Data, response: URLResponse
        do { (data, response) = try await send() } catch let e as URLError {
            if e.code == .cancelled { throw CancellationError() }
            throw APIError.offline
        }
        guard let http = response as? HTTPURLResponse else { throw APIError.offline }
        if isSignIn, http.statusCode < 300, let t = Self.sessionToken(http.value(forHTTPHeaderField: "Set-Cookie")) { store.save(t) }
        if http.statusCode < 300 { return data }
        if http.statusCode == 401 && !isSignIn { throw APIError.signedOut }
        struct E: Decodable { let error: String? }
        let text = (try? JSONDecoder().decode(E.self, from: data))?.error
        throw APIError.message(Self.forPhone(text) ?? "LahLah Post had a problem (\(http.statusCode)). Try again in a moment.")
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        do { return try JSONDecoder().decode(T.self, from: data) } catch {
            throw APIError.message("LahLah Post sent an answer this version doesn't understand. Update the app and try again.")
        }
    }

    static func sessionToken(_ header: String?) -> String? {
        guard let m = header?.firstMatch(of: /sp_session=([^;,\s]+)/) else { return nil }
        return String(m.1)
    }

    /// Server messages are written for the website; plans and the Users page aren't in the app.
    static func forPhone(_ text: String?) -> String? {
        guard var t = text, !t.isEmpty else { return nil }
        t = t.replacing(/\s*Upgrade[^.]*\./, with: "")
        t = t.replacingOccurrences(of: "on the Users page", with: "in the Account tab")
        return t
    }
}

private final class UploadProgress: NSObject, URLSessionTaskDelegate {
    private let report: @Sendable (Double) -> Void
    init(_ report: @escaping @Sendable (Double) -> Void) { self.report = report }
    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData sent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend total: Int64) {
        if total > 0 { report(Double(totalBytesSent) / Double(total)) }
    }
}
