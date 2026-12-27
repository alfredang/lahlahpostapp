import SwiftUI

@main
struct LahLahPostApp: App {
    @State private var model = AppModel()
    @AppStorage(ThemeChoice.key) private var theme = ThemeChoice.light

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(.accentColor)
                .preferredColorScheme(theme.scheme)
                .task { await model.start() }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        switch model.phase {
        case .loading:
            ZStack { Theme.background.ignoresSafeArea(); LogoMark(size: 72) }
        case .signedOut:
            SignInView()
        case .offline:
            ContentUnavailableView {
                Label("Can't reach LahLah Post", systemImage: "wifi.slash")
            } description: {
                Text("Check your connection and try again.")
            } actions: {
                Button("Try again") { Task { await model.start() } }.buttonStyle(.borderedProminent).tint(Theme.solid)
            }
        case .signedIn:
            MainTabs()
        }
    }
}

struct MainTabs: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            Tab("Post", systemImage: "plus.rectangle.on.rectangle", value: AppModel.Tab.post) { ComposeView(composer: model.composer, social: model.social) }
            Tab("History", systemImage: "clock", value: AppModel.Tab.history) { HistoryView() }
            Tab("Account", systemImage: "person.crop.circle", value: AppModel.Tab.account) { AccountView() }
        }
        .sheet(item: $model.choosingPage) { PageSheet(channel: $0) }
    }
}
