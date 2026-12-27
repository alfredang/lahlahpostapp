import PhotosUI
import SwiftUI

/// A post in words, with or without an image: say what it's about, and AI writes one for each channel.
struct SocialForm: View {
    @Bindable var social: SocialComposer

    var body: some View {
        Card(title: "What's the post about?") {
            TextField("What's the post about?", text: $social.brief, prompt: Text("Our new weekend pottery class for beginners starts on 6 February. Eight places, clay and firing included."), axis: .vertical)
                .lineLimit(4...10).inputBox().accessibilityIdentifier("brief")
            Text("Put in the facts you want mentioned: dates, prices, links. AI won't add its own.").font(.subheadline).foregroundStyle(.secondary)
        }
        ChannelsCard(mode: .social, chosen: $social.draft.networks)
        ImageCard(social: social)
        posts
        TimingCard(timing: $social.draft.timing, date: $social.draft.date)
    }

    private var posts: some View {
        Card(title: "Your posts") {
            if social.isWriting {
                HStack(spacing: 10) { ProgressView(); Text("Writing your posts") }
            } else {
                Button { social.write() } label: {
                    Label(social.editing ? "Write again and replace" : "Write my posts", systemImage: "wand.and.stars").fontWeight(.semibold).frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.bordered)
                .disabled(social.brief.trimmed.isEmpty)
                .accessibilityIdentifier("write-posts")
            }
            if let e = social.writeError { Text(e).font(.callout).foregroundStyle(.red) }
            if let n = social.note { Text(n).font(.subheadline).foregroundStyle(.secondary) }
            if social.editing {
                ForEach(social.draft.chosen) { n in
                    WordBox(label: n == .instagram ? n.captionLabel : "\(n.name) post", text: Binding(get: { social.draft.posts[n] ?? "" }, set: { social.draft.posts[n] = $0 }),
                            limit: n.captionLimit, lines: 4...12, id: "post-\(n.rawValue)")
                }
            } else {
                Text("What you typed is sent to an AI service, Anthropic's Claude.").font(.subheadline).foregroundStyle(.secondary)
                Button("I'll write them myself") { social.editing = true }.font(.callout.weight(.medium)).accessibilityIdentifier("write-myself")
            }
        }
    }
}

private struct ImageCard: View {
    @Bindable var social: SocialComposer
    @State private var item: PhotosPickerItem?

    private var isDone: Bool { if case .done = social.picture { true } else { false } }

    var body: some View {
        Card(title: "Image") {
            Picker("Image", selection: Binding(get: { social.image }, set: { social.choose($0) })) { ForEach(ImageChoice.allCases) { Text($0.label).tag($0) } }
                .pickerStyle(.segmented)
            if case .done(_, let preview, _) = social.picture {
                Image(uiImage: preview).resizable().scaledToFit().frame(maxWidth: 320)
                    .clipShape(.rect(cornerRadius: 12, style: .continuous))
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("The image that goes with your post").accessibilityIdentifier("picture")
            }
            switch social.image {
            case .none: EmptyView()
            case .ai: ai
            case .own: own
            }
            if case .failed(let m) = social.picture { Text(m).font(.callout).foregroundStyle(.red) }
        }
    }

    @ViewBuilder private var ai: some View {
        if social.canMakeImages == false {
            Text("AI images aren't available yet. Add your own image, or post without one.").font(.subheadline).foregroundStyle(.secondary)
        } else {
            Text("What should it show?").font(.subheadline.weight(.semibold))
            TextField("What should it show?", text: $social.describe, prompt: Text("Leave empty and AI picks something that fits your post"), axis: .vertical)
                .lineLimit(2...6).inputBox().accessibilityIdentifier("describe")
            if social.picture == .working {
                HStack(spacing: 10) { ProgressView(); Text("Making your image. This can take a minute.") }
            } else {
                Button(isDone ? "Make another" : "Make the image") { social.makeImage() }
                    .buttonStyle(.bordered).disabled(social.describe.trimmed.isEmpty).accessibilityIdentifier("make-image")
            }
            Text(isDone ? "Check it before you post." : "The description is sent to an AI service, OpenAI.").font(.subheadline).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var own: some View {
        if social.picture == .working {
            HStack(spacing: 10) { ProgressView(); Text("Uploading your image") }
        } else {
            PhotosPicker(isDone ? "Choose another image" : "Choose an image", selection: $item, matching: .images)
                .buttonStyle(.bordered).accessibilityIdentifier("pick-image")
                .onChange(of: item) { _, new in
                    guard let new else { return }
                    item = nil
                    social.take { try? await new.loadTransferable(type: Data.self) }
                }
        }
        if case .done(_, _, cropped: true) = social.picture {
            Text("Cropped to a shape Instagram accepts. This is what gets posted.").font(.subheadline).foregroundStyle(.secondary)
        }
    }
}
