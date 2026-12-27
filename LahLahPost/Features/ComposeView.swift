import PhotosUI
import SwiftUI

struct ComposeView: View {
    @Bindable var composer: Composer
    @Bindable var social: SocialComposer
    @Environment(AppModel.self) private var model
    @State private var error: String?
    @State private var writing = false

    var body: some View {
        NavigationStack {
            Group {
                if model.mode == .video, let sent = composer.sent {
                    PostStatusView(post: sent, anotherLabel: "Post another video") { composer.startAnother() }
                } else if model.mode == .social, let sent = social.sent {
                    PostStatusView(post: sent, anotherLabel: "Write another post") { social.startAnother() }
                } else {
                    form
                }
            }
            .background(Theme.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
        }
        .errorAlert($error)
        .sheet(isPresented: $writing) { WriteSheet(composer: composer) }
    }

    private var title: String {
        if model.mode == .video { composer.sent == nil ? "Post a video" : "Your post" }
        else { social.sent == nil ? "Write a social post" : "Your post" }
    }

    private var form: some View {
        @Bindable var model = model
        return ScrollView {
            VStack(spacing: 14) {
                Picker("Kind of post", selection: $model.mode) { ForEach(Mode.allCases) { Text($0.label).tag($0) } }.pickerStyle(.segmented)
                if model.mode == .social {
                    SocialForm(social: social)
                } else {
                    VideoCard(composer: composer)
                    ChannelsCard(mode: .video, chosen: $composer.draft.networks)
                    if !composer.draft.chosen.isEmpty { WordsCard(composer: composer, write: { writing = true }) }
                    if composer.draft.networks.contains(.tiktok) { TikTokCard(composer: composer) }
                    TimingCard(timing: $composer.draft.timing, date: $composer.draft.date)
                }
            }
            .padding(16)
            .readable()
        }
        .scrollDismissesKeyboard(.immediately)
        .safeAreaInset(edge: .bottom) { sendBar }
    }

    private var sendBar: some View {
        let video = model.mode == .video
        let problem = video ? composer.problem : social.problem
        let sending = video ? composer.isSending : social.isSending
        return VStack(spacing: 8) {
            if let problem {
                Text(problem).font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("problem")
            } else if video, sending, case .uploading(let p) = composer.upload {
                Text("Uploading \(p.formatted(.percent.precision(.fractionLength(0)))). Keep the app open.").font(.subheadline).foregroundStyle(.secondary)
            }
            Button {
                Task { error = await model.attempt { if video { try await composer.send() } else { try await social.send() } } }
            } label: {
                if sending { ProgressView() } else { Text(action) }
            }
            .buttonStyle(PrimaryButton())
            .disabled(problem != nil || sending)
            .accessibilityIdentifier("send")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .readable()
        .background(.bar)
    }

    private var action: String {
        let video = model.mode == .video
        let count = video ? composer.draft.chosen.count : social.draft.chosen.count
        switch video ? composer.draft.timing : social.draft.timing {
        case .draft: return "Save draft"
        case .schedule: return "Schedule"
        case .now: return count > 1 ? "Post to \(count) channels" : "Post"
        }
    }
}

// MARK: - Shared by both kinds of post

struct ChannelsCard: View {
    let mode: Mode
    @Binding var chosen: Set<Network>
    @Environment(AppModel.self) private var model

    var body: some View {
        Card(title: "Where should it go?") {
            if let profiles = model.info?.profiles, profiles.count > 1 {
                Choice(title: "Profile", selection: Binding(get: { model.profile?.id ?? "" }, set: { id in profiles.first { $0.id == id }.map(model.choose) })) {
                    ForEach(profiles) { Text($0.name).tag($0.id) }
                }
            }
            ForEach(mode.networks + mode.extras.filter { model.profile?.channel($0)?.isConnected == true }) { n in
                let channel = model.profile?.channel(n)
                if channel?.isConnected == true {
                    Toggle(isOn: Binding(get: { chosen.contains(n) }, set: { if $0 { chosen.insert(n) } else { chosen.remove(n) } })) {
                        channelLabel(n, channel!.handle)
                    }
                    .accessibilityIdentifier("toggle-\(n.rawValue)")
                } else {
                    ConnectButton(network: n) { busy in
                        HStack {
                            channelLabel(n, channel.state)
                            Spacer()
                            if busy { ProgressView() } else { Text(channel.connectLabel).fontWeight(.semibold) }
                        }
                        .contentShape(.rect)
                    }
                }
            }
        }
    }

    private func channelLabel(_ n: Network, _ detail: String) -> some View {
        HStack(spacing: 12) {
            NetworkIcon(platform: n.rawValue, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(n.name).font(.body.weight(.semibold)).foregroundStyle(Color.primary)
                Text(detail).font(.subheadline).foregroundStyle(Color.secondary).lineLimit(1)
            }
        }
        .frame(minHeight: 44)
    }
}

struct TimingCard: View {
    @Binding var timing: PostTiming
    @Binding var date: Date

    var body: some View {
        Card(title: "When?") {
            Picker("When", selection: $timing) { ForEach(PostTiming.allCases) { Text($0.label).tag($0) } }
                .pickerStyle(.segmented)
            if timing == .schedule {
                DatePicker("Date and time", selection: $date, in: Date()...)
            } else if timing == .draft {
                Text("Saved in History. Nothing is posted until you say so.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Video

private struct VideoCard: View {
    let composer: Composer
    @State private var item: PhotosPickerItem?
    @State private var browsing = false
    @State private var loading = false

    var body: some View {
        Card {
            if composer.file == nil {
                let loading = loading // the picker's label is built off the main actor
                PhotosPicker(selection: $item, matching: .videos, preferredItemEncoding: .current) {
                    VStack(spacing: 10) {
                        if loading { ProgressView().controlSize(.large) } else { Image(systemName: "video.badge.plus").font(.system(size: 40)) }
                        Text(loading ? "Getting your video" : "Choose a video").font(.title3.bold())
                        Text("Up to 1 GB. Vertical suits all three channels.").font(.subheadline).foregroundStyle(Color.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 170)
                    .contentShape(.rect)
                }
                .disabled(loading)
                .accessibilityIdentifier("pick")
                Button("Choose from Files") { browsing = true }.font(.callout.weight(.medium)).frame(maxWidth: .infinity)
                if case .failed(let m) = composer.upload { Text(m).font(.callout).foregroundStyle(.red) }
            } else {
                HStack(alignment: .top, spacing: 14) {
                    ZStack {
                        Color.black
                        if let t = composer.thumbnail { Image(uiImage: t).resizable().scaledToFit() }
                    }
                    .frame(width: 96, height: 150)
                    .clipShape(.rect(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(composer.file!.lastPathComponent).font(.body.weight(.semibold)).lineLimit(2)
                        if let s = composer.seconds { Text(Duration.seconds(s).formatted(.time(pattern: .minuteSecond))).font(.subheadline).foregroundStyle(.secondary) }
                        status
                        Button("Remove", role: .destructive) { item = nil; composer.removeVideo() }.font(.callout.weight(.medium)).padding(.top, 4)
                    }
                }
            }
        }
        .onChange(of: item) { _, new in
            guard let new else { return }
            loading = true
            Task {
                if let v = try? await new.loadTransferable(type: PickedVideo.self) { loading = false; await composer.take(v.url) }
                else { loading = false; composer.couldNotRead() }
                item = nil
            }
        }
        .fileImporter(isPresented: $browsing, allowedContentTypes: [.movie]) { result in
            guard case .success(let url) = result else { return }
            Task {
                let ok = url.startAccessingSecurityScopedResource()
                let copy = try? PickedVideo(copying: url)
                if ok { url.stopAccessingSecurityScopedResource() }
                if let copy { await composer.take(copy.url) } else { composer.couldNotRead() }
            }
        }
        #if DEBUG
        .task {
            // UI tests can't drive the system photo picker reliably.
            if composer.file == nil, let p = ProcessInfo.processInfo.environment["LAHLAH_VIDEO"], let v = try? PickedVideo(copying: URL(filePath: p)) {
                await composer.take(v.url)
            }
        }
        #endif
    }

    @ViewBuilder private var status: some View {
        switch composer.upload {
        case .uploading(let p):
            ProgressView(value: p) { Text("Uploading \(p.formatted(.percent.precision(.fractionLength(0))))").font(.subheadline) }
        case .done:
            Label("Uploaded", systemImage: "checkmark.circle.fill").font(.subheadline).foregroundStyle(.green).accessibilityIdentifier("uploaded")
        case .failed(let m):
            Text(m).font(.subheadline).foregroundStyle(.red)
            Button("Try again") { composer.retryUpload() }.font(.callout.weight(.semibold))
        case .none:
            EmptyView()
        }
    }
}

// MARK: - Words

private struct WordsCard: View {
    @Bindable var composer: Composer
    let write: () -> Void

    var body: some View {
        Card(title: "What should it say?") {
            // AI writes for the video networks; other channels start from what it wrote for those.
            if composer.draft.chosen.contains(where: Mode.video.networks.contains) {
                Button(action: write) {
                    Label("Write it for me", systemImage: "wand.and.stars").fontWeight(.semibold).frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("write")
            }
            if let note = composer.copyNote { Text(note).font(.subheadline).foregroundStyle(.secondary) }

            if composer.draft.networks.contains(.youtube) {
                WordBox(label: "YouTube title", text: $composer.draft.title, limit: 100, lines: 1...3, id: "title")
                let ideas = composer.titleIdeas.filter { $0 != composer.draft.title }
                if !ideas.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Or use").font(.subheadline).foregroundStyle(.secondary)
                        ForEach(ideas, id: \.self) { t in Button(t) { composer.draft.title = t }.font(.callout).multilineTextAlignment(.leading) }
                    }
                }
                Choice(title: "Who can watch on YouTube", selection: $composer.draft.youtubePrivacy) {
                    ForEach(["public", "unlisted", "private"], id: \.self) { Text(PrivacyLabel.text($0)).tag($0) }
                }
            }
            if composer.draft.isSplit {
                ForEach(composer.draft.chosen) { n in
                    WordBox(label: n.captionLabel, text: Binding(get: { composer.draft.ownCaptions[n] ?? composer.draft.caption }, set: { composer.draft.ownCaptions[n] = $0 }),
                        limit: n.captionLimit, lines: 3...10, id: "caption-\(n.rawValue)")
                }
                Button("Use one caption for every channel") { composer.shareCaption() }.font(.callout.weight(.medium))
            } else {
                WordBox(label: "Caption and hashtags", text: $composer.draft.caption, limit: composer.draft.chosen.map(\.captionLimit).min() ?? 2200, lines: 3...10, id: "caption")
                if composer.draft.chosen.count > 1 {
                    Button("Write a different caption for each") { composer.splitCaptions() }.font(.callout.weight(.medium))
                }
            }
        }
    }

}

struct WordBox: View {
    let label: String
    @Binding var text: String
    let limit: Int
    let lines: ClosedRange<Int>
    let id: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).font(.subheadline.weight(.semibold))
                Spacer()
                let n = text.utf16.count // counted as the server counts
                Text("\(n) of \(limit.formatted())").font(.caption.monospacedDigit()).foregroundStyle(n > limit ? Color.red : Color.secondary)
            }
            TextField(label, text: $text, prompt: Text(""), axis: .vertical).lineLimit(lines).inputBox().accessibilityIdentifier(id)
        }
    }
}

private struct WriteSheet: View {
    let composer: Composer
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var topic = ""
    @State private var busy = false
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("What is the video about?").font(.title3.bold())
                    TextField("Topic", text: $topic, prompt: Text("A 40-second tip on keeping sourdough starter alive while you travel"), axis: .vertical)
                        .lineLimit(4...8).focused($focused).inputBox().accessibilityIdentifier("topic")
                    Text("You get a title, captions, hashtags and emoji for each channel. This text is sent to an AI service, Anthropic's Claude. Your video isn't.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let error { Text(error).font(.callout).foregroundStyle(.red) }
                    Button {
                        busy = true
                        Task {
                            error = await model.attempt { try await composer.write(topic: topic.trimmed); dismiss() }
                            busy = false
                        }
                    } label: { if busy { ProgressView() } else { Text(composer.draft.isSplit ? "Write and replace" : "Write") } }
                    .buttonStyle(PrimaryButton())
                    .disabled(busy || topic.trimmed.isEmpty)
                    .accessibilityIdentifier("write-now")
                }
                .padding(20)
                .readable()
            }
            .background(Theme.background)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(busy)
        .onAppear {
            topic = [composer.draft.title, composer.draft.caption].map(\.trimmed).filter { !$0.isEmpty }.joined(separator: "\n")
            focused = true
        }
    }
}

// MARK: - TikTok

/// TikTok's rules for apps that post: show the account, ask who can watch with
/// nothing chosen, leave interactions off, ask about promotion, name the terms.
private struct TikTokCard: View {
    @Bindable var composer: Composer
    @Environment(AppModel.self) private var model

    var body: some View {
        Card(title: "TikTok settings") {
            if let c = composer.creator {
                Text("Posting as **\(c.nickname)**\(c.username.map { " (@\($0))" } ?? "")")
                Choice(title: "Who can watch", selection: $composer.draft.tiktok.privacy) {
                    Text("Choose").tag(String?.none)
                    ForEach(c.privacyOptions.filter { !(composer.draft.tiktok.brandedContent && $0 == "SELF_ONLY") }, id: \.self) { Text(PrivacyLabel.text($0)).tag(String?.some($0)) }
                }
                .accessibilityIdentifier("tiktok-privacy")
                if composer.draft.tiktok.brandedContent && c.privacyOptions.contains("SELF_ONLY") {
                    Text("Branded content can't be set to Only me.").font(.subheadline).foregroundStyle(.secondary)
                }
                Toggle("Allow comments", isOn: $composer.draft.tiktok.allowComment).disabled(c.commentDisabled)
                Toggle("Allow Duet", isOn: $composer.draft.tiktok.allowDuet).disabled(c.duetDisabled)
                Toggle("Allow Stitch", isOn: $composer.draft.tiktok.allowStitch).disabled(c.stitchDisabled)
                Toggle("Promotes a brand, product or service", isOn: $composer.draft.tiktok.discloses)
                if composer.draft.tiktok.discloses {
                    Toggle(isOn: $composer.draft.tiktok.ownBrand) { option("Your brand", "You are promoting yourself or your own business.") }
                    Toggle(isOn: Binding(get: { composer.draft.tiktok.brandedContent }, set: { composer.draft.tiktok.setBranded($0) })) {
                        option("Branded content", "You are promoting another brand or a third party.")
                    }
                    if composer.draft.tiktok.ownBrand || composer.draft.tiktok.brandedContent {
                        Text("TikTok will label your video “\(composer.draft.tiktok.brandedContent ? "Paid partnership" : "Promotional content")”.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Text(terms).font(.footnote).foregroundStyle(.secondary)
            } else if let e = composer.creatorError {
                Text(e).foregroundStyle(.red)
                Button("Try again") { Task { await load() } }.fontWeight(.semibold)
            } else {
                HStack(spacing: 10) { ProgressView(); Text("Getting your TikTok account details") }
            }
        }
        .task(id: composer.profile?.id) { await load() }
    }

    private func load() async { _ = await model.attempt { try await composer.loadCreator() } }

    private func option(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading) { Text(title).fontWeight(.semibold); Text(detail).font(.subheadline).foregroundStyle(.secondary) }
    }

    private var terms: AttributedString {
        let music = "[Music Usage Confirmation](https://www.tiktok.com/legal/page/global/music-usage-confirmation/en)"
        let branded = "[Branded Content Policy](https://www.tiktok.com/legal/page/global/bc-policy/en)"
        let which = composer.draft.tiktok.brandedContent ? "\(branded) and \(music)" : music
        let s = "By posting, you agree to TikTok's \(which). It can take a few minutes for the video to appear on your profile."
        return (try? AttributedString(markdown: s)) ?? AttributedString(s)
    }
}
