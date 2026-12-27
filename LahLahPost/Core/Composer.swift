import AVFoundation
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

/// A video copied into the app's own temporary folder.
struct PickedVideo: Transferable, Sendable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { try PickedVideo(copying: $0.file) }
    }

    init(copying source: URL) throws {
        let folder = URL.temporaryDirectory.appending(path: "picked/\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        url = folder.appending(path: source.lastPathComponent)
        try FileManager.default.copyItem(at: source, to: url)
    }

    static func clearAll() { try? FileManager.default.removeItem(at: .temporaryDirectory.appending(path: "picked")) }
}

@MainActor @Observable
final class Composer {
    enum Upload: Equatable { case none, uploading(Double), done(StoredMedia), failed(String) }
    static let maxBytes = 1024 * 1024 * 1024

    var draft = PostDraft()
    private(set) var file: URL?
    private(set) var seconds: Double?
    private(set) var thumbnail: UIImage?
    private(set) var upload = Upload.none
    private(set) var profile: Profile?
    private(set) var creator: TikTokCreator?
    private(set) var creatorError: String?
    private(set) var titleIdeas: [String] = []
    private(set) var copyNote: String?
    private(set) var isSending = false
    /// The post that was just sent; the screen shows its progress.
    var sent: Post?

    private let api: API
    private var uploadTask: Task<StoredMedia, Error>?

    init(api: API) { self.api = api }

    // MARK: Channels

    func use(profile p: Profile?) {
        let changed = p?.id != profile?.id
        let before = profile?.connected ?? []
        profile = p
        let ready = p?.connected ?? [], main = Set(Mode.video.networks)
        // A channel that was just connected is almost certainly wanted.
        draft.networks = changed ? ready.intersection(main) : draft.networks.intersection(ready).union(ready.subtracting(before).intersection(main))
        if changed || !ready.contains(.tiktok) { draft.tiktok = TikTokOptions(); creator = nil }
    }

    func loadCreator() async throws {
        guard let id = profile?.id, draft.networks.contains(.tiktok) else { return }
        creatorError = nil
        do { creator = try await api.tiktokCreator(profileId: id) } catch let e as APIError {
            if e == .signedOut { throw e }
            creatorError = e.localizedDescription
        }
    }

    // MARK: Video

    func take(_ url: URL) async {
        removeVideo()
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= Self.maxBytes else {
            upload = .failed("That video is over 1 GB. Choose a smaller one.")
            return
        }
        file = url
        upload = .uploading(0)
        startUpload(url)
        let asset = AVURLAsset(url: url)
        if let d = try? await asset.load(.duration).seconds, d.isFinite, file == url { seconds = d }
        let maker = AVAssetImageGenerator(asset: asset)
        maker.appliesPreferredTrackTransform = true
        maker.maximumSize = CGSize(width: 900, height: 900)
        if let shot = try? await maker.image(at: CMTime(seconds: min(1, (seconds ?? 0) / 2), preferredTimescale: 600)).image, file == url {
            thumbnail = UIImage(cgImage: shot)
        }
    }

    func couldNotRead() { removeVideo(); upload = .failed("That video couldn't be opened. Try another one.") }

    func retryUpload() { if let file { startUpload(file) } }

    func removeVideo() {
        uploadTask?.cancel()
        uploadTask = nil
        file = nil
        seconds = nil
        thumbnail = nil
        upload = .none
    }

    private func startUpload(_ url: URL) {
        upload = .uploading(0)
        uploadTask = Task { [api, weak self] in
            // Keep going for a while if the user leaves, and keep the screen on.
            UIApplication.shared.isIdleTimerDisabled = true
            let background = BackgroundTime()
            defer {
                UIApplication.shared.isIdleTimerDisabled = false
                background.end()
            }
            do {
                let media = try await api.upload(url) { p in
                    Task { @MainActor in
                        guard let self, self.file == url, case .uploading = self.upload else { return }
                        self.upload = .uploading(p)
                    }
                }
                try Task.checkCancellation()
                if let self, self.file == url { self.upload = .done(media) }
                return media
            } catch {
                if let self, self.file == url, !Task.isCancelled { self.upload = .failed(error.localizedDescription) }
                throw error
            }
        }
    }

    // MARK: Words

    func write(topic: String) async throws {
        let main = Mode.video.networks
        let written = try await api.write(topic: topic, networks: draft.chosen.filter(main.contains))
        // The other channels have no version of their own, so they start from the closest one.
        let closest = [Network.instagram, .tiktok, .youtube].compactMap { written.copy[$0.rawValue]?.caption }.first
        for n in draft.chosen { draft.ownCaptions[n] = written.copy[n.rawValue]?.caption ?? (main.contains(n) ? nil : closest) }
        if let t = written.copy[Network.youtube.rawValue]?.title { draft.title = t }
        titleIdeas = written.titleOptions
        copyNote = written.note
    }

    func splitCaptions() { for n in draft.chosen where draft.ownCaptions[n] == nil { draft.ownCaptions[n] = draft.caption } }

    func shareCaption() {
        if draft.caption.trimmed.isEmpty { draft.caption = draft.chosen.map { draft.caption(for: $0) }.first { !$0.isEmpty } ?? "" }
        draft.ownCaptions = [:]
    }

    // MARK: Sending

    var problem: String? {
        if file == nil { return "Add a video" }
        if case .failed = upload { return "The video didn't upload. Try again." }
        return draft.problem(videoSeconds: seconds, creator: creator)
    }

    func send() async throws {
        guard problem == nil, let profile, let uploadTask, !isSending else { return }
        isSending = true
        defer { isSending = false }
        let media = try await uploadTask.value
        // The wait may have been long; a chosen time can pass meanwhile.
        if let p = draft.problem(videoSeconds: seconds, creator: creator) { throw APIError.message(p) }
        sent = try await api.send(draft.fields(profileId: profile.id, media: media), timing: draft.timing, networks: draft.chosen)
    }

    func startAnother() {
        let networks = draft.networks
        clearPost()
        draft.networks = networks
    }

    func reset() {
        clearPost()
        profile = nil
        creator = nil
    }

    private func clearPost() {
        removeVideo()
        PickedVideo.clearAll()
        draft = PostDraft()
        titleIdeas = []
        copyNote = nil
        sent = nil
    }
}

extension API {
    /// Sends a post and returns it as the server has it.
    func send(_ fields: [String: String], timing: PostTiming, networks: [Network]) async throws -> Post {
        let id = try await create(fields)
        // It is posted by now; failing to read it back changes nothing.
        if let p = try? await post(id) { return p }
        return Post(requestId: id, status: timing == .now ? "publishing" : timing == .draft ? "draft" : "scheduled",
                    title: fields["title"] ?? "", scheduledDate: nil, createdAt: "",
                    results: Dictionary(uniqueKeysWithValues: networks.map { ($0.rawValue, PostResult(status: "pending")) }))
    }
}

/// The short extra time iOS gives an app that was just left. It must be handed back, or iOS closes the app.
@MainActor
private final class BackgroundTime {
    private var id = UIBackgroundTaskIdentifier.invalid
    init() { id = UIApplication.shared.beginBackgroundTask { [weak self] in MainActor.assumeIsolated { self?.end() } } }
    func end() {
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
