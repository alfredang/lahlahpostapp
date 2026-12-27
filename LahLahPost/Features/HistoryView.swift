import SwiftUI

struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var posts: [Post]?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Group {
                if let posts, !posts.isEmpty {
                    List(posts) { p in
                        NavigationLink(value: p.id) { row(p) }.listRowBackground(Theme.card)
                    }
                    .scrollContentBackground(.hidden)
                } else if posts != nil {
                    ContentUnavailableView {
                        Label("No posts yet", systemImage: "clock")
                    } description: { Text("Posts you send, schedule or save show up here.") } actions: {
                        Button("Make a post") { model.tab = .post }.buttonStyle(.borderedProminent).tint(Theme.solid)
                    }
                } else if let error {
                    ContentUnavailableView {
                        Label("Couldn't load your posts", systemImage: "wifi.slash")
                    } description: { Text(error) } actions: { Button("Try again") { Task { await load() } }.buttonStyle(.borderedProminent).tint(Theme.solid) }
                } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            }
            .background(Theme.background)
            .navigationTitle("History")
            .navigationDestination(for: String.self) { id in
                if let p = posts?.first(where: { $0.id == id }) {
                    PostStatusView(post: p, another: nil).background(Theme.background).navigationTitle("Post").navigationBarTitleDisplayMode(.inline)
                }
            }
            .refreshable { await load() }
            .onAppear { Task { await load() } }
        }
    }

    private func load() async {
        error = await model.attempt { posts = try await model.api.posts() }
    }

    private func row(_ p: Post) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(p.title.isEmpty ? "Untitled" : p.title).font(.body.weight(.semibold)).lineLimit(2)
            HStack(spacing: 8) {
                ForEach(p.orderedResults, id: \.platform) { NetworkIcon(platform: $0.platform, size: 16) }
                Text(p.heading).foregroundStyle(p.status == "failed" ? Color.red : Color.secondary)
                Spacer()
                if let d = (p.scheduledDate ?? p.createdAt).isoDate { Text(d, format: .dateTime.day().month().hour().minute()).foregroundStyle(.secondary) }
            }
            .font(.subheadline)
        }
        .padding(.vertical, 4)
    }
}

/// One post: progress while it publishes, then a link or a reason per channel.
struct PostStatusView: View {
    @State var post: Post
    /// Set right after posting; nil when opened from History.
    let another: (() -> Void)?
    let anotherLabel: String

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    @State private var busy = false
    @State private var confirmDelete = false

    init(post: Post, anotherLabel: String = "", another: (() -> Void)?) {
        _post = State(initialValue: post)
        self.another = another
        self.anotherLabel = anotherLabel
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(post.heading).font(.largeTitle.bold()).accessibilityIdentifier("heading")
                Text(detail).foregroundStyle(.secondary)
                Card {
                    ForEach(post.orderedResults, id: \.platform) { row($0.platform, $0.result) }
                }
                if let another { Button(anotherLabel, action: another).buttonStyle(PrimaryButton()).accessibilityIdentifier("another") }
                if ["draft", "scheduled"].contains(post.status) {
                    Button(post.status == "draft" ? "Post now" : "Post now instead") { run { try await model.api.publishNow(post.id) } }
                        .buttonStyle(.bordered).controlSize(.large)
                    Button("Delete", role: .destructive) { confirmDelete = true }.buttonStyle(.bordered).controlSize(.large)
                } else if ["failed", "partial"].contains(post.status) {
                    Button("Try the failed channels again") { run { try await model.api.retry(post.id) } }.buttonStyle(.bordered).controlSize(.large)
                }
            }
            .disabled(busy)
            .padding(16)
            .readable()
        }
        .errorAlert($error)
        .confirmationDialog("Delete this post? It won't be published.", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task {
                    error = await model.attempt { try await model.api.delete(post.id) }
                    if error == nil { if let another { another() } else { dismiss() } }
                }
            }
        }
        .task(id: post.status) {
            while post.status == "publishing", !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2.5))
                if let p = try? await model.api.post(post.id) { post = p }
            }
        }
    }

    private var detail: String {
        switch post.status {
        case "scheduled": post.scheduledDate?.isoDate.map { "It goes out on \($0.formatted(date: .complete, time: .shortened))." } ?? "It goes out at the time you chose."
        case "draft": "Nothing has been posted."
        case "publishing": "Each network takes a minute or two. You can close the app; posting carries on."
        case "published": "Open each link to see how it looks."
        default: "The reason is beside each channel."
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        busy = true
        Task {
            error = await model.attempt { try await work(); post = try await model.api.post(post.id) }
            busy = false
        }
    }

    private func row(_ platform: String, _ r: PostResult) -> some View {
        HStack(alignment: .top, spacing: 12) {
            NetworkIcon(platform: platform, size: 26)
            VStack(alignment: .leading, spacing: 4) {
                Text(Network.displayName(platform)).fontWeight(.semibold)
                if let e = r.error { Text(API.forPhone(e) ?? e).font(.subheadline).foregroundStyle(.red) }
                else if let u = r.url.flatMap(URL.init) { Link("Open on \(Network.displayName(platform))", destination: u).font(.subheadline.weight(.medium)) }
            }
            Spacer()
            if r.status == "published" { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel("Posted") }
            else if r.status == "failed" { Image(systemName: "xmark.circle.fill").foregroundStyle(.red).accessibilityLabel("Failed") }
            else if post.status == "publishing" && r.isWorking { ProgressView() }
        }
        .frame(minHeight: 40)
    }
}
