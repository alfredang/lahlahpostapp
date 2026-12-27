import UIKit

struct TikTokOptions: Equatable, Sendable {
    // TikTok requires that nothing here is chosen for the user.
    var privacy: String?
    var allowComment = false
    var allowDuet = false
    var allowStitch = false
    var discloses = false
    var ownBrand = false
    var brandedContent = false

    /// Why this can't go to TikTok yet, or nil when it can.
    func problem(creator: TikTokCreator?) -> String? {
        guard let creator else { return "Waiting for your TikTok account details" }
        guard let privacy, creator.privacyOptions.contains(privacy) else { return "Choose who can watch on TikTok" }
        if discloses && !ownBrand && !brandedContent { return "Say what the TikTok video promotes" }
        return nil
    }

    mutating func setBranded(_ on: Bool) {
        brandedContent = on
        // TikTok refuses paid partnerships that only the creator can see.
        if on && privacy == "SELF_ONLY" { privacy = nil }
    }
}

enum PostTiming: String, CaseIterable, Identifiable, Sendable {
    case now, schedule, draft
    var id: String { rawValue }
    var label: String {
        switch self {
        case .now: "Now"
        case .schedule: "Schedule"
        case .draft: "Draft"
        }
    }
}

/// Everything the user chose for one post, and the rules for sending it.
struct PostDraft: Equatable, Sendable {
    var networks: Set<Network> = []
    var title = ""
    /// Used by every network that has no caption of its own.
    var caption = ""
    var ownCaptions: [Network: String] = [:]
    var youtubePrivacy = "public"
    var tiktok = TikTokOptions()
    var timing = PostTiming.now
    var date = Date().addingTimeInterval(3600)

    var chosen: [Network] { Network.allCases.filter(networks.contains) }
    var isSplit: Bool { chosen.contains { ownCaptions[$0] != nil } }
    func caption(for n: Network) -> String { (ownCaptions[n] ?? caption).trimmed }

    /// The first thing standing in the way, in words for the user.
    func problem(videoSeconds: Double?, creator: TikTokCreator?, now: Date = Date()) -> String? {
        if chosen.isEmpty { return "Choose at least one channel" }
        if networks.contains(.youtube) && title.trimmed.isEmpty && caption(for: .youtube).isEmpty { return "Add a title for YouTube" }
        if networks.contains(.youtube) && title.trimmed.utf16.count > 100 { return "The YouTube title is too long" }
        let empty = chosen.filter { $0 != .youtube && caption(for: $0).isEmpty }
        if !empty.isEmpty { return "Write a caption for \(empty.map(\.name).formatted(.list(type: .and)))" }
        if let long = chosen.first(where: { caption(for: $0).utf16.count > $0.captionLimit }) {
            return "The \(long.captionLabel) is too long"
        }
        if let videoSeconds {
            let long = chosen.filter { videoSeconds > ($0 == .tiktok ? creator?.maxSeconds ?? $0.maxSeconds : $0.maxSeconds) }
            if !long.isEmpty { return "This video is too long for \(long.map(\.name).formatted(.list(type: .and)))" }
        }
        if networks.contains(.tiktok), let p = tiktok.problem(creator: creator) { return p }
        if timing == .schedule && date <= now { return "Pick a time in the future" }
        return nil
    }

    /// The form fields `POST /api/internal/posts` expects.
    func fields(profileId: String, media: StoredMedia) throws -> [String: String] {
        var overrides: [String: String] = [:]
        for n in chosen {
            // The caption stands alone here, so the title isn't repeated above it.
            if n != .youtube { overrides["\(n.rawValue)_title"] = "" }
            if ownCaptions[n] != nil { overrides["\(n.rawValue)_description"] = caption(for: n) }
        }
        let shared = caption.trimmed.isEmpty ? chosen.map { caption(for: $0) }.first { !$0.isEmpty } ?? "" : caption.trimmed
        let firstLine = caption(for: .youtube).split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        var tk: [String: Any] = [
            "allowComment": tiktok.allowComment, "allowDuet": tiktok.allowDuet, "allowStitch": tiktok.allowStitch,
            "brandOrganic": tiktok.discloses && tiktok.ownBrand, "brandContent": tiktok.discloses && tiktok.brandedContent,
        ]
        if let p = tiktok.privacy { tk["privacy"] = p }
        var options: [String: Any] = [:]
        if networks.contains(.youtube) { options["youtube"] = ["privacy": youtubePrivacy] }
        if networks.contains(.tiktok) { options["tiktok"] = tk }

        var f = [
            "profileId": profileId,
            "type": "video",
            "title": title.trimmed.isEmpty ? String(firstLine.prefix(100)) : title.trimmed,
            "description": shared,
            "overrides": try Self.json(overrides),
            "platforms": try Self.json(chosen.map(\.rawValue)),
            "stagedMedia": String(decoding: try JSONEncoder().encode([media]), as: UTF8.self),
            "options": try Self.json(options),
            "mode": timing.rawValue,
            "background": "true",
        ]
        if timing == .schedule { f["scheduledAt"] = date.formatted(.iso8601) }
        return f
    }

    fileprivate static func json(_ v: Any) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: v, options: [.sortedKeys]), as: UTF8.self)
    }
}

enum ImageChoice: String, CaseIterable, Identifiable, Sendable {
    case none, ai, own
    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: "None"
        case .ai: "AI image"
        case .own: "My own"
        }
    }
}

/// The image that goes with a post.
enum Picture: Equatable, Sendable {
    case none, working, done(StoredMedia, UIImage, cropped: Bool), failed(String)
}

/// One post in words, with or without an image, written separately for each network.
struct SocialDraft: Equatable, Sendable {
    var networks: Set<Network> = []
    var posts: [Network: String] = [:]
    var timing = PostTiming.now
    var date = Date().addingTimeInterval(3600)

    var chosen: [Network] { Mode.social.networks.filter(networks.contains) }
    func post(for n: Network) -> String { (posts[n] ?? "").trimmed }

    /// The first thing standing in the way, in words for the user.
    func problem(image: ImageChoice, picture: Picture, now: Date = Date()) -> String? {
        if chosen.isEmpty { return "Choose at least one channel" }
        let wordless = chosen.filter { post(for: $0).isEmpty }
        if wordless.count == chosen.count { return "Write your posts first" }
        if !wordless.isEmpty { return "Write a post for \(wordless.map(\.name).formatted(.list(type: .and)))" }
        let long = chosen.filter { post(for: $0).utf16.count > $0.captionLimit }
        if !long.isEmpty { return "Shorten the post for \(long.map(\.name).formatted(.list(type: .and)))" }
        if image != .none {
            switch picture {
            case .done: break
            case .working: return image == .ai ? "Making your image" : "Uploading your image"
            case .none, .failed: return image == .ai ? "Make the image, or choose None" : "Add your image, or choose None"
            }
        } else if networks.contains(.instagram) { return "Instagram needs an image. Add one, or turn Instagram off" }
        if timing == .schedule && date <= now { return "Pick a time in the future" }
        return nil
    }

    /// The form fields `POST /api/internal/posts` expects.
    func fields(profileId: String, media: StoredMedia?) throws -> [String: String] {
        let first = chosen.first.map { post(for: $0) } ?? ""
        var overrides: [String: String] = [:]
        for n in chosen {
            // The post stands alone, so the title isn't repeated above it.
            overrides["\(n.rawValue)_title"] = ""
            overrides["\(n.rawValue)_description"] = post(for: n)
        }
        let firstLine = first.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        var f = [
            "profileId": profileId,
            "type": media == nil ? "text" : "photos",
            "title": String(firstLine.trimmed.prefix(100)),
            "description": first,
            "overrides": try PostDraft.json(overrides),
            "platforms": try PostDraft.json(chosen.map(\.rawValue)),
            "stagedMedia": String(decoding: try JSONEncoder().encode(media.map { [$0] } ?? []), as: UTF8.self),
            "mode": timing.rawValue,
            "background": "true",
        ]
        if timing == .schedule { f["scheduledAt"] = date.formatted(.iso8601) }
        return f
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
