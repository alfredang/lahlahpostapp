#if DEBUG
import UIKit

/// Answers the app's requests from memory, for UI tests and previews: LAHLAH_DEMO=1.
/// Left out of release builds.
final class DemoServer: URLProtocol, @unchecked Sendable {
    static let isOn = ProcessInfo.processInfo.environment["LAHLAH_DEMO"] == "1"

    private final class State: @unchecked Sendable {
        let lock = NSLock()
        var polls = 0
        var gone: Set<String> = []
        var page: String?
        var sentTitle = "", sentTo: [String] = []
        var posts: [[String: Any]] = [
            post("p1", "How to feed a sourdough starter", "published", -86_400),
            post("p2", "Three knife cuts every cook needs", "scheduled", -3_600, at: 72_000),
        ]
        static func post(_ id: String, _ title: String, _ status: String, _ age: Double, at: Double? = nil, to: [String] = ["youtube", "tiktok", "instagram"]) -> [String: Any] {
            let f = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
            let r: [String: Any] = status == "published" ? ["status": "published", "url": "https://example.com"] : ["status": "pending"]
            return ["request_id": id, "status": status, "title": title, "created_at": Date().addingTimeInterval(age).formatted(f),
                    "scheduled_date": at.map { Date().addingTimeInterval($0).formatted(f) as Any } ?? NSNull(),
                    "results": Dictionary(uniqueKeysWithValues: to.map { ($0, r) })]
        }
    }
    private static let state = State()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        if request.httpMethod == "POST", request.url!.path() == "/api/internal/posts" { Self.read(request) }
        let (status, body, headers) = Self.answer(request)
        let data = request.url!.path().hasPrefix("/api/media/") ? Self.picture() : try! JSONSerialization.data(withJSONObject: body)
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: headers)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    /// The title and channels from the posted form.
    private static func read(_ r: URLRequest) {
        var data = r.httpBody ?? Data()
        if let s = r.httpBodyStream {
            s.open()
            var buffer = [UInt8](repeating: 0, count: 65_536)
            while case let n = s.read(&buffer, maxLength: buffer.count), n > 0 { data.append(contentsOf: buffer[..<n]) }
            s.close()
        }
        let form = String(decoding: data, as: UTF8.self)
        func field(_ name: String) -> String {
            guard let a = form.range(of: "name=\"\(name)\"\r\n\r\n"), let b = form.range(of: "\r\n--", range: a.upperBound..<form.endIndex) else { return "" }
            return String(form[a.upperBound..<b.lowerBound])
        }
        state.lock.withLock {
            state.sentTitle = field("title")
            state.sentTo = (try? JSONDecoder().decode([String].self, from: Data(field("platforms").utf8))) ?? []
        }
    }

    /// A bowl on a table, in place of an AI image.
    private static func picture() -> Data {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 1024, height: 1280), format: f).jpegData(withCompressionQuality: 0.9) { c in
            UIColor(red: 0.91, green: 0.85, blue: 0.76, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 1024, height: 1280))
            UIColor(red: 0.61, green: 0.42, blue: 0.27, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 860, width: 1024, height: 420))
            UIColor(red: 0.18, green: 0.43, blue: 0.96, alpha: 1).setFill()
            let bowl = UIBezierPath(arcCenter: CGPoint(x: 512, y: 700), radius: 300, startAngle: 0, endAngle: .pi, clockwise: true)
            bowl.fill()
            UIColor(red: 0.11, green: 0.27, blue: 0.66, alpha: 1).setFill()
            UIBezierPath(ovalIn: CGRect(x: 212, y: 650, width: 600, height: 100)).fill()
        }
    }

    private static func answer(_ r: URLRequest) -> (Int, [String: Any], [String: String]) {
        state.lock.lock()
        defer { state.lock.unlock() }
        let q = Dictionary(uniqueKeysWithValues: (URLComponents(url: r.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        let ok: [String: String] = [:]
        switch (r.httpMethod ?? "GET", r.url!.path()) {
        case ("POST", "/api/auth/login"), ("POST", "/api/auth/verify-otp"):
            return (200, ["success": true], ["Set-Cookie": "sp_session=demo; Path=/; HttpOnly"])
        case ("GET", "/api/internal/profiles"):
            let all = [("c1", "youtube", "Sunny Side Kitchen"), ("c2", "tiktok", "sunnysidekitchen"), ("c3", "instagram", "sunnysidekitchen"), ("c4", "linkedin", "Sunny Side Kitchen"), ("c5", "facebook", state.page ?? "Facebook")]
            let accounts = all.filter { !state.gone.contains($0.0) }.map { c -> [String: Any] in
                if c.1 == "facebook", state.page == nil {
                    return ["id": c.0, "platform": c.1, "handle": c.2, "status": "pending_page", "pages": [["id": "g1", "name": "Sunny Side Kitchen"], ["id": "g2", "name": "Sunny Side Bakes"]]]
                }
                return ["id": c.0, "platform": c.1, "handle": c.2, "status": "connected"]
            }
            return (200, ["success": true, "email": "sunny@example.com", "profiles": [["id": "d1", "name": "My-channels", "accounts": accounts]]], ok)
        case ("DELETE", "/api/internal/social-accounts"):
            state.gone.insert(q["id"] ?? "")
            return (200, ["success": true], ok)
        case ("PATCH", "/api/internal/social-accounts"):
            state.page = "Sunny Side Kitchen"
            return (200, ["success": true], ok)
        case ("GET", "/api/internal/image"):
            return (200, ["success": true, "ready": true], ok)
        case ("POST", "/api/internal/image"):
            return (200, ["success": true, "media": ["path": "i", "name": "image.jpg", "size": 1, "mime": "image/jpeg"], "url": "/api/media/i?exp=1&sig=x"], ok)
        case ("POST", "/api/internal/social-copy"):
            return (200, ["success": true, "written_by": "ai", "image_prompt": "A hand-thrown blue bowl on a wooden table in morning light",
                          "copy": ["facebook": ["caption": "We're opening the studio on Saturdays. Our beginners' pottery class starts on 6 February, with eight places and all the clay and firing included.\n\nWhat would you make first?"],
                                   "linkedin": ["caption": "Most people haven't worked with clay since school.\n\nOn 6 February we start a Saturday pottery class for beginners. It has eight places, and clay and firing are included.\n\nWho on your team would enjoy it?\n\n#pottery #teamactivities #craft"],
                                   "instagram": ["caption": "Your first bowl starts here.\n\nBeginners' pottery, Saturdays from 6 February. Eight places, clay and firing included.\n\nWho are you bringing?\n\n#pottery #potteryclass #beginnerpottery"]]], ok)
        case ("GET", "/api/internal/tiktok/creator"):
            return (200, ["success": true, "creator": ["nickname": "Sunny Side Kitchen", "username": "sunnysidekitchen", "privacyOptions": ["PUBLIC_TO_EVERYONE", "MUTUAL_FOLLOW_FRIENDS", "SELF_ONLY"], "commentDisabled": false, "duetDisabled": false, "stitchDisabled": true, "maxSeconds": 600]], ok)
        case ("POST", "/api/internal/media/stream"):
            return (200, ["success": true, "media": ["path": "k", "name": "clip.mp4", "size": 1, "mime": "video/mp4"]], ok)
        case ("POST", "/api/internal/copy"):
            return (200, ["success": true, "written_by": "ai", "title_options": ["Keep Your Sourdough Starter Alive on Holiday", "Going Away? Do This to Your Starter First"],
                          "copy": ["youtube": ["title": "Keep Your Sourdough Starter Alive on Holiday", "caption": "Going away for a week? Dry your sourdough starter on baking paper and it will keep for months.\n\n#sourdough #sourdoughstarter #breadbaking"],
                                   "tiktok": ["caption": "Your starter can survive your holiday 🍞 Dry it, jar it, go. #sourdough #sourdoughstarter #bakingtips"],
                                   "instagram": ["caption": "Off on holiday? Your starter will be fine 🍞\n\nSpread it thin, let it dry, keep the flakes in a jar.\n\nWhat's your starter called?\n\n#sourdough #sourdoughstarter #homebaker"]]], ok)
        case ("POST", "/api/internal/posts"):
            state.polls = 0
            state.posts.insert(State.post("new", state.sentTitle, "publishing", 0, to: state.sentTo), at: 0)
            return (200, ["success": true, "requestId": "new", "status": "publishing"], ok)
        case ("GET", "/api/internal/posts"):
            guard let id = q["requestId"] else { return (200, ["success": true, "posts": state.posts], ok) }
            state.polls += 1
            if id == "new", state.polls > 2 { state.posts[0] = State.post("new", state.sentTitle, "published", 0, to: state.sentTo) }
            guard let p = state.posts.first(where: { $0["request_id"] as? String == id }) else { return (404, ["success": false, "error": "Not found"], ok) }
            return (200, ["success": true, "post": p], ok)
        case ("DELETE", "/api/internal/posts"):
            state.posts.removeAll { $0["request_id"] as? String == q["requestId"] }
            return (200, ["success": true], ok)
        default:
            return (200, ["success": true], ok)
        }
    }
}
#endif
