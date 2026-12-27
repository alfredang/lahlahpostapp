import AuthenticationServices
import SwiftUI

/// Signs in to a network in the system's own browser sheet, so the app never
/// sees the user's password for it.
struct ConnectButton<Label: View>: View {
    let network: Network
    @ViewBuilder let label: (_ busy: Bool) -> Label

    @Environment(AppModel.self) private var model
    @Environment(\.webAuthenticationSession) private var web
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        Button {
            if let c = model.profile?.channel(network), c.needsPage { model.choosingPage = c; return }
            busy = true
            Task {
                error = await model.attempt(connect)
                busy = false
            }
        } label: { label(busy) }
        .disabled(busy)
        .errorAlert($error)
        .accessibilityIdentifier("connect-\(network.rawValue)")
    }

    private func connect() async throws {
        guard let profile = model.profile else { return }
        let url = try await model.api.connectURL(network, profile: profile)
        let back: URL
        do { back = try await web.authenticate(using: url, callbackURLScheme: Config.callbackScheme) } catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin { return }
        try await model.refresh()
        if let c = model.profile?.channel(network), c.needsPage { model.choosingPage = c }
        if let m = network.connectProblem(back) { throw APIError.message(m) }
    }
}

extension Channel? {
    /// In words, whether a channel is ready.
    var state: String {
        guard let c = self else { return "Not connected" }
        return c.isConnected ? c.handle : c.needsPage ? "No Page chosen" : "Needs you to sign in again"
    }
    var connectLabel: String {
        guard let c = self else { return "Connect" }
        return c.needsPage ? "Choose a Page" : "Reconnect"
    }
}

/// Facebook posts go to a Page, so a new connection needs one chosen.
struct PageSheet: View {
    let channel: Channel
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var pageId = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        let pages = channel.pages ?? []
        NavigationStack {
            Form {
                Group {
                    if pages.isEmpty {
                        Section {
                            TextField("Page ID", text: $pageId).keyboardType(.numbersAndPunctuation).textInputAutocapitalization(.never).autocorrectionDisabled()
                            Button("Use this Page") { use(pageId.trimmed) }.disabled(pageId.trimmed.isEmpty)
                        } footer: { Text("Facebook didn't list your Pages, so enter the Page's ID. On your Page, open the ⋯ menu, then About this profile, then Page transparency.") }
                    } else {
                        Section { ForEach(pages) { p in Button(p.name) { use(p.id) }.accessibilityIdentifier("page-\(p.id)") } } footer: { Text("Your posts go to the Page you choose.") }
                    }
                    Section { Button("Use a different Facebook login") { run { try await model.api.disconnect(channel: channel.id); try await model.refresh(); dismiss() } } }
                    if let error { Text(error).foregroundStyle(.red) }
                }
                .listRowBackground(Theme.card)
            }
            .disabled(busy)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Which Facebook Page?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Later") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func use(_ page: String) { run { try await model.choosePage(channel, page: page) } }
    private func run(_ work: @escaping () async throws -> Void) {
        busy = true
        Task { error = await model.attempt(work); busy = false }
    }
}

extension Network {
    /// What to tell the user when the sign-in sheet comes back; nil when it worked.
    func connectProblem(_ back: URL) -> String? {
        let status = URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "status" }?.value
        switch status {
        // Facebook still needs its Page chosen, which the app asks for next.
        case "connected", "select-page", "enter-page-id": return nil
        case "no-pages": return "That Facebook login doesn't manage a Page. LahLah Post posts to Pages, not to personal profiles."
        case "denied": return "\(name) wasn't connected because permission wasn't given."
        case "not-configured": return "\(name) isn't available on LahLah Post yet."
        case "invalid-state": return "That took too long. Try connecting \(name) again."
        default:
            return self == .instagram
                ? "Instagram didn't connect. You need a professional account: in Instagram, open Settings, then Account type."
                : "\(name) didn't connect. Try again."
        }
    }
}
