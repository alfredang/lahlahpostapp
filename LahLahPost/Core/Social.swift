import ImageIO
import SwiftUI

/// A post in words for Facebook, LinkedIn and Instagram, while it is being made.
@MainActor @Observable
final class SocialComposer {
    var draft = SocialDraft()
    var brief = ""
    private(set) var image = ImageChoice.none
    var describe = ""
    /// False when this server can't make images; nil until it has said.
    private(set) var canMakeImages: Bool?
    // One picture per source, so switching between them loses nothing.
    private var made = Picture.none
    private var own = Picture.none
    var picture: Picture { image == .ai ? made : image == .own ? own : .none }
    /// The boxes with the posts are open.
    var editing = false
    private(set) var isWriting = false
    private(set) var writeError: String?
    private(set) var note: String?
    private(set) var isSending = false
    /// The post that was just sent; the screen shows its progress.
    var sent: Post?

    @ObservationIgnored weak var model: AppModel?
    private let api: API
    private var profile: Profile?
    @ObservationIgnored private var writer: Task<Void, Never>?
    @ObservationIgnored private var maker: Task<Void, Never>?
    @ObservationIgnored private var taker: Task<Void, Never>?

    init(api: API) { self.api = api }

    var problem: String? { draft.problem(image: image, picture: picture) }

    func use(profile p: Profile?) {
        let changed = p?.id != profile?.id
        let before = profile?.connected ?? []
        profile = p
        let ready = p?.connected ?? [], mine = Set(Mode.social.networks)
        // A channel that was just connected is almost certainly wanted.
        draft.networks = changed ? ready.intersection(mine) : draft.networks.intersection(ready).union(ready.subtracting(before).intersection(mine))
    }

    func choose(_ c: ImageChoice) {
        image = c
        if c == .ai, canMakeImages == nil { Task { _ = await model?.attempt { canMakeImages = try await api.imagesReady() } } }
    }

    func write() {
        guard !isWriting, !brief.trimmed.isEmpty else { return }
        isWriting = true
        writeError = nil
        writer = Task {
            let problem = await model?.attempt {
                let w = try await api.writeSocial(topic: brief.trimmed)
                try Task.checkCancellation()
                // All three come back, so a channel turned on later already has its post.
                for n in Mode.social.networks { draft.posts[n] = w.copy[n.rawValue]?.caption }
                note = w.note
                editing = true
                if image == .ai, canMakeImages != false {
                    switch made {
                    case .done, .working: break
                    case .none, .failed:
                        if describe.trimmed.isEmpty { describe = w.imagePrompt ?? "" }
                        makeImage()
                    }
                }
            }
            if Task.isCancelled { return }
            writeError = problem ?? nil
            isWriting = false
        }
    }

    func makeImage() {
        let prompt = describe.trimmed
        guard !prompt.isEmpty else { return }
        maker?.cancel()
        made = .working
        maker = Task {
            var done: Picture?
            let problem = await model?.attempt {
                let i = try await api.makeImage(prompt)
                guard let preview = UIImage(data: try await api.file(i.url)) else { throw APIError.message("The image couldn't be shown. Make another.") }
                done = .done(i.media, preview, cropped: false)
            }
            if !Task.isCancelled { made = done ?? .failed((problem ?? nil) ?? "The image couldn't be made. Try again.") }
        }
    }

    /// Takes the user's own photo; nil when it couldn't be read.
    func take(_ load: @escaping @MainActor () async -> Data?) {
        taker?.cancel()
        own = .working
        taker = Task {
            guard let data = await load(), let photo = await PickedPhoto.read(data) else {
                if !Task.isCancelled { own = .failed("That image couldn't be opened. Try another one.") }
                return
            }
            var done: Picture?
            let problem = await model?.attempt { done = .done(try await api.uploadPhoto(photo.jpeg), photo.preview, cropped: photo.cropped) }
            if !Task.isCancelled { own = done ?? .failed((problem ?? nil) ?? "The image didn't upload. Try again.") }
        }
    }

    func send() async throws {
        guard problem == nil, let profile, !isSending else { return }
        isSending = true
        defer { isSending = false }
        var media: StoredMedia?
        if case .done(let m, _, _) = picture { media = m }
        sent = try await api.send(draft.fields(profileId: profile.id, media: media), timing: draft.timing, networks: draft.chosen)
    }

    func startAnother() {
        let networks = draft.networks
        clear()
        draft.networks = networks
    }

    func reset() {
        clear()
        profile = nil
    }

    private func clear() {
        for t in [writer, maker, taker] { t?.cancel() }
        draft = SocialDraft()
        brief = ""
        image = .none
        describe = ""
        made = .none
        own = .none
        editing = false
        isWriting = false
        writeError = nil
        note = nil
        sent = nil
    }
}

/// The largest centred part of a photo Instagram accepts, and the size to draw it at. Same rule as the website's photo-fit.ts.
struct PhotoFit: Equatable, Sendable {
    let x, y, width, height, outWidth, outHeight: Int
    let cropped: Bool
    private static let tallest = 4.0 / 5, widest = 1.91
    static let maxWidth = 1440 // Instagram's widest; anything larger is thrown away

    init(_ w0: Int, _ h0: Int) {
        let ratio = Double(w0) / Double(h0)
        width = ratio > Self.widest ? Int(Double(h0) * Self.widest) : w0
        height = ratio < Self.tallest ? Int(Double(w0) / Self.tallest) : h0
        let scale = min(1, Double(Self.maxWidth) / Double(width))
        x = (w0 - width) / 2
        y = (h0 - height) / 2
        outWidth = Int((Double(width) * scale).rounded())
        outHeight = Int((Double(height) * scale).rounded())
        cropped = width != w0 || height != h0
    }
}

struct PickedPhoto: Sendable {
    let jpeg: Data
    let preview: UIImage
    let cropped: Bool

    /// Nil when the file isn't an image this phone can open.
    static func read(_ data: Data) async -> PickedPhoto? {
        await Task.detached(priority: .userInitiated) { () -> PickedPhoto? in
            guard let photo = upright(data) else { return nil }
            let f = PhotoFit(photo.width, photo.height)
            guard let part = photo.cropping(to: CGRect(x: f.x, y: f.y, width: f.width, height: f.height)) else { return nil }
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true // JPEG has no transparency
            format.preferredRange = .standard
            let size = CGSize(width: f.outWidth, height: f.outHeight)
            let out = UIGraphicsImageRenderer(size: size, format: format).image { c in
                UIColor.white.setFill()
                c.fill(CGRect(origin: .zero, size: size))
                UIImage(cgImage: part).draw(in: CGRect(origin: .zero, size: size))
            }
            guard let jpeg = out.jpegData(compressionQuality: 0.9) else { return nil }
            return PickedPhoto(jpeg: jpeg, preview: out, cropped: f.cropped)
        }.value
    }

    /// The photo the right way up, and no larger than it needs to be.
    private static func upright(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = info[kCGImagePropertyPixelWidth] as? Double, let h = info[kCGImagePropertyPixelHeight] as? Double, w > 0, h > 0 else { return nil }
        // The short side stays at 1440 or more, so the crop is still sharp.
        let scale = min(1, Double(PhotoFit.maxWidth) / min(w, h), 8192 / max(w, h))
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Int((max(w, h) * scale).rounded()),
        ] as CFDictionary)
    }
}
