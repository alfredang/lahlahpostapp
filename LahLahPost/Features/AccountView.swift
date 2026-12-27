import SwiftUI

struct AccountView: View {
    @Environment(AppModel.self) private var model
    @State private var error: String?
    @State private var removing: Channel?
    @State private var confirmSignOut = false
    @State private var confirmDelete = false
    @State private var busy = false
    @AppStorage(ThemeChoice.key) private var theme = ThemeChoice.light

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section("Channels") {
                        ForEach(Network.allCases) { n in
                            let channel = model.profile?.channel(n)
                            HStack(spacing: 12) {
                                NetworkIcon(platform: n.rawValue, size: 26)
                                VStack(alignment: .leading) {
                                    Text(n.name).fontWeight(.semibold)
                                    Text(channel.state).font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let channel, channel.isConnected {
                                    Button("Disconnect") { removing = channel }.buttonStyle(.borderless).tint(.secondary)
                                } else {
                                    ConnectButton(network: n) { busy in if busy { ProgressView() } else { Text(channel.connectLabel).fontWeight(.semibold) } }.buttonStyle(.borderless)
                                }
                            }
                            .frame(minHeight: 44)
                        }
                    }
                    Section("Theme") {
                        Picker("Theme", selection: $theme) { ForEach(ThemeChoice.allCases) { Text($0.label).tag($0) } }.pickerStyle(.segmented).labelsHidden()
                    }
                    Section("About") {
                        Link("Privacy Policy", destination: Config.privacy)
                        Link("Terms", destination: Config.terms)
                        Link("YouTube Terms of Service", destination: URL(string: "https://www.youtube.com/t/terms")!)
                        Link("Google Privacy Policy", destination: URL(string: "https://policies.google.com/privacy")!)
                        Link("Email support", destination: Config.support)
                        LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                    }
                    Section {
                        Button("Sign out") { confirmSignOut = true }
                        Button("Delete account", role: .destructive) { confirmDelete = true }.accessibilityIdentifier("delete-account")
                    } header: { Text("Signed in as \(model.info?.email ?? "")").textCase(nil) } footer: {
                        Text("Deleting removes your LahLah Post account, connected channels and post history. Posts already on your channels stay there.")
                    }
                }
                .listRowBackground(Theme.card)
            }
            .disabled(busy)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Account")
            .refreshable { error = await model.attempt { try await model.refresh() } }
        }
        .errorAlert($error)
        .confirmationDialog("Disconnect \(removing.map { Network.displayName($0.platform) } ?? "")? Scheduled posts to it will fail.", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { c in
            Button("Disconnect", role: .destructive) { run { try await model.api.disconnect(channel: c.id); try await model.refresh() } }
        }
        .confirmationDialog("Sign out of LahLah Post?", isPresented: $confirmSignOut, titleVisibility: .visible) { Button("Sign out", role: .destructive) { model.signOut() } }
        .alert("Delete your account?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete account", role: .destructive) { run { try await model.api.deleteAccount(); model.signOut() } }
        } message: { Text("Your account, channels, scheduled posts and history are deleted now. This can't be undone.") }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        busy = true
        Task { error = await model.attempt(work); busy = false }
    }
}
