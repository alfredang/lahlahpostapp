import Foundation

enum Network: String, CaseIterable, Codable, Identifiable, Sendable {
    case youtube, tiktok, instagram, facebook, linkedin

    var id: String { rawValue }
    var name: String {
        switch self {
        case .youtube: "YouTube"
        case .tiktok: "TikTok"
        case .instagram: "Instagram"
        case .facebook: "Facebook"
        case .linkedin: "LinkedIn"
        }
    }
    var captionLabel: String { self == .youtube ? "YouTube description" : "\(name) caption" }
    /// Same limits as the server's platform list.
    var captionLimit: Int {
        switch self {
        case .youtube: 5000
        case .tiktok, .instagram: 2200
        case .facebook: 63_206
        case .linkedin: 3000
        }
    }
    var maxSeconds: Double {
        switch self {
        case .youtube: 43_200
        case .tiktok: 600
        case .instagram: 900
        case .facebook: 14_400
        case .linkedin: 600
        }
    }

    static func displayName(_ id: String) -> String { Network(rawValue: id)?.name ?? id.capitalized }
}

/// The two kinds of post the app makes, each with the channels it is meant for.
enum Mode: String, CaseIterable, Identifiable, Sendable {
    case video, social
    var id: String { rawValue }
    var label: String { self == .video ? "Video marketing" : "Social marketing" }
    var networks: [Network] { self == .video ? [.youtube, .tiktok, .instagram] : [.facebook, .linkedin, .instagram] }
    /// Channels that also take this kind of post, offered once they are connected.
    var extras: [Network] { self == .video ? [.facebook, .linkedin] : [] }
}

struct FacebookPage: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let name: String
}

struct Channel: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let platform: String
    let handle: String
    let status: String
    var pages: [FacebookPage]?
    var isConnected: Bool { status == "connected" }
    /// Facebook signed in, but the user hasn't said which Page to post to.
    var needsPage: Bool { status == "pending_page" }
}

struct Profile: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let accounts: [Channel]
    func channel(_ n: Network) -> Channel? { accounts.first { $0.platform == n.rawValue } }
    var connected: Set<Network> { Set(Network.allCases.filter { channel($0)?.isConnected == true }) }
}

struct AccountInfo: Codable, Equatable, Sendable {
    let email: String
    let profiles: [Profile]
}

/// The server's reference to an uploaded file, sent back as it came.
struct StoredMedia: Codable, Equatable, Sendable {
    let path: String
    let name: String
    let size: Int
    let mime: String
}

struct PostResult: Codable, Equatable, Sendable {
    let status: String
    var url: String?
    var error: String?
    var isWorking: Bool { status == "publishing" || status == "pending" }
}

struct Post: Codable, Identifiable, Equatable, Sendable {
    let requestId: String
    let status: String
    let title: String
    let scheduledDate: String?
    let createdAt: String
    let results: [String: PostResult]

    var id: String { requestId }
    enum CodingKeys: String, CodingKey {
        case requestId = "request_id", status, title, scheduledDate = "scheduled_date", createdAt = "created_at", results
    }

    /// The app's own networks first, then anything posted from the website.
    var orderedResults: [(platform: String, result: PostResult)] {
        let order = Network.allCases.map(\.rawValue)
        return results
            .sorted { (order.firstIndex(of: $0.key) ?? 99, $0.key) < (order.firstIndex(of: $1.key) ?? 99, $1.key) }
            .map { ($0.key, $0.value) }
    }

    var heading: String {
        switch status {
        case "draft": return "Draft saved"
        case "scheduled": return "Scheduled"
        case "published": return "Posted"
        case "partial":
            let live = results.values.filter { $0.status == "published" }.count
            return "Posted to \(live) of \(results.count) channels"
        case "failed": return "Not posted"
        default: return "Publishing"
        }
    }
}

struct TikTokCreator: Codable, Equatable, Sendable {
    let nickname: String
    let username: String?
    let privacyOptions: [String]
    let commentDisabled: Bool
    let duetDisabled: Bool
    let stitchDisabled: Bool
    let maxSeconds: Double?
}

struct WrittenCopy: Codable, Sendable {
    struct Item: Codable, Sendable { let title: String?; let caption: String }
    let note: String?
    let titleOptions: [String]
    let copy: [String: Item]
    enum CodingKeys: String, CodingKey { case note, titleOptions = "title_options", copy }
}

struct WrittenPosts: Codable, Sendable {
    let note: String?
    let copy: [String: WrittenCopy.Item]
    let imagePrompt: String?
    enum CodingKeys: String, CodingKey { case note, copy, imagePrompt = "image_prompt" }
}

struct MadeImage: Codable, Sendable {
    let media: StoredMedia
    let url: String
}

enum PrivacyLabel {
    static func text(_ value: String) -> String {
        switch value {
        case "public": "Public"
        case "unlisted": "Unlisted"
        case "private": "Private"
        case "PUBLIC_TO_EVERYONE": "Everyone"
        case "MUTUAL_FOLLOW_FRIENDS": "Friends"
        case "FOLLOWER_OF_CREATOR": "Followers"
        case "SELF_ONLY": "Only me"
        default: value
        }
    }
}

extension String {
    /// The server writes dates with milliseconds.
    var isoDate: Date? { try? Date(self, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) }
}
