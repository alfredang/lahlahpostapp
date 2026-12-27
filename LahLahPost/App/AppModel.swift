import SwiftUI

@MainActor @Observable
final class AppModel {
    enum Phase { case loading, signedOut, offline, signedIn }
    enum Tab { case post, history, account }

    let api = API()
    let composer: Composer
    let social: SocialComposer
    var mode = Mode.video
    /// The Facebook connection waiting for the user to pick a Page.
    var choosingPage: Channel?
    private(set) var phase = Phase.loading
    private(set) var info: AccountInfo?
    var tab = Tab.post
    /// Shown once on the sign-in screen after a session ends by itself.
    var signInNotice: String?

    private(set) var profileId: String? = UserDefaults.standard.string(forKey: "profileId") {
        didSet { UserDefaults.standard.set(profileId, forKey: "profileId") }
    }
    var profile: Profile? { info?.profiles.first { $0.id == profileId } ?? info?.profiles.first }

    init() {
        composer = Composer(api: api)
        social = SocialComposer(api: api)
        social.model = self
    }

    func start() async {
        #if DEBUG
        if ProcessInfo.processInfo.environment["LAHLAH_RESET"] == "1" { api.store.save(nil) }
        #endif
        guard api.store.token != nil else { phase = .signedOut; return }
        do { try await refresh(); phase = .signedIn } catch APIError.signedOut { expire() } catch { if info == nil { phase = .offline } }
    }

    func signedIn() async throws {
        try await refresh()
        signInNotice = nil
        tab = .post
        phase = .signedIn
    }

    func refresh() async throws {
        var fresh = try await api.account()
        if fresh.profiles.isEmpty {
            // The website groups accounts in profiles; a phone user needs just one.
            try await api.createProfile("My-channels")
            fresh = try await api.account()
        }
        info = fresh
        use(profile)
    }

    func choose(profile p: Profile) {
        profileId = p.id
        use(p)
    }

    private func use(_ p: Profile?) {
        composer.use(profile: p)
        social.use(profile: p)
    }

    func choosePage(_ c: Channel, page: String) async throws {
        try await api.choosePage(channel: c.id, page: page)
        try await refresh()
        choosingPage = nil
    }

    /// Runs an action and turns a dead session into the sign-in screen. Returns the message to show.
    func attempt(_ work: () async throws -> Void) async -> String? {
        do { try await work(); return nil } catch APIError.signedOut { expire(); return nil } catch is CancellationError { return nil } catch { return error.localizedDescription }
    }

    func signOut() {
        api.store.save(nil)
        info = nil
        profileId = nil
        composer.reset()
        social.reset()
        mode = .video
        choosingPage = nil
        phase = .signedOut
    }

    private func expire() {
        signOut()
        signInNotice = "You've been signed out. Sign in to carry on."
    }
}
