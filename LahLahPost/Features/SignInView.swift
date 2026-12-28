import SwiftUI

struct SignInView: View {
    private enum Step { case email, code, password }
    private enum Field { case email, code, password }

    @Environment(AppModel.self) private var model
    @State private var step = Step.email
    @State private var email = ""
    @State private var code = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?
    @FocusState private var focus: Field?
    @State private var shows = Mode.video
    @State private var size = CGSize.zero
    @State private var scrolled = false
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize = 38

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                Group {
                    if wide {
                        HStack(spacing: 48) {
                            VStack(alignment: .leading, spacing: 24) { welcome; form }.frame(maxWidth: 460)
                            stage.frame(maxWidth: 640)
                        }
                        .frame(minHeight: size.height - 48)
                    } else {
                        VStack(alignment: .leading, spacing: 18) { welcome; stage; form }
                            .frame(maxWidth: roomy ? 800 : 520, minHeight: max(0, size.height - 24), alignment: .top)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, wide ? 24 : 12)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 6 } action: { scrolled = $1 }
            // Keeps scrolled text from running under the clock.
            .overlay(alignment: .top) {
                Color.clear.frame(height: 0).frame(maxWidth: .infinity).background(.bar, ignoresSafeAreaEdges: .top).opacity(scrolled ? 1 : 0)
            }
            // Brings the whole form above the keyboard, not just the box being typed in.
            .onChange(of: focus) { _, new in
                if new != nil && !wide { withAnimation { reader.scrollTo("form", anchor: .top) } }
            }
        }
        .background { HeroPaper() }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .onChange(of: code) { _, new in if new.count == 6 && !busy { submit() } }
    }

    /// An iPad, either way up.
    private var roomy: Bool { size.width >= 760 }
    /// An iPad on its side: words and form beside the hero. Judged by width alone, because the
    /// height shrinks with the keyboard, and switching then rebuilds the box being typed in.
    private var wide: Bool { size.width >= 1050 }

    private var stage: some View {
        HeroStage(mode: $shows, paused: focus != nil).fixedSize(horizontal: false, vertical: true)
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                LogoMark(size: 38)
                Text("LahLah \(Text("Post").foregroundStyle(Color.accentColor))").font(.title3.bold())
            }
            .padding(.bottom, 4)
            Text("Post everywhere at once")
                .font(.system(size: titleSize * (wide ? 1.3 : roomy ? 1.5 : 1), weight: .heavy)).tracking(-0.8)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            // Both lines keep their place, so the page doesn't jump when they swap.
            ZStack(alignment: .topLeading) {
                line("Send one video to YouTube, TikTok and Instagram, each with its own caption.", .video)
                line("Let AI write a post for Facebook, LinkedIn and Instagram.", .social)
            }
        }
    }

    private func line(_ text: String, _ mode: Mode) -> some View {
        Text(text).font(roomy ? .title3 : .body).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            .opacity(shows == mode ? 1 : 0)
            .animation(.easeInOut(duration: 0.3), value: shows)
            .accessibilityHidden(shows != mode)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let notice = model.signInNotice { Text(notice).font(.callout) }
            VStack(alignment: .leading, spacing: 14) {
                if step == .code {
                    Text("We sent a 6-digit code to \(email.trimmed).")
                    TextField("6-digit code", text: $code, prompt: hint("6-digit code"))
                        .keyboardType(.numberPad).textContentType(.oneTimeCode)
                        .font(.title2.monospacedDigit()).focused($focus, equals: .code).signInBox()
                        .accessibilityIdentifier("code")
                } else {
                    TextField("Email", text: $email, prompt: hint("Email"))
                        .keyboardType(.emailAddress).textContentType(.username)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .focused($focus, equals: .email).signInBox()
                        .accessibilityIdentifier("email")
                    if step == .password {
                        SecureField("Password", text: $password, prompt: hint("Password"))
                            .textContentType(.password).focused($focus, equals: .password).signInBox()
                            .accessibilityIdentifier("password")
                    }
                }
                if let error { Text(error).font(.callout).foregroundStyle(.red).accessibilityIdentifier("error") }
                Button(action: submit) {
                    if busy { ProgressView() } else { Text(step == .email ? "Email me a code" : "Sign in") }
                }
                .buttonStyle(PrimaryButton())
                .disabled(busy || !ready)
                .accessibilityIdentifier("submit")
            }

            Button(alternative) {
                error = nil
                code = ""
                step = step == .email ? .password : .email
                focus = .email
            }
            .font(.callout.weight(.medium))
            .disabled(busy)

            if !wide { Spacer(minLength: 0) }
            Text("New here? Signing in with a code makes your account. By continuing you agree to the [Terms](\(Config.terms.absoluteString)) and [Privacy Policy](\(Config.privacy.absoluteString)).")
                .font(.footnote).foregroundStyle(Theme.muted)
        }
        .id("form")
    }

    private func hint(_ text: String) -> Text { Text(text).foregroundStyle(Theme.muted) }

    private var alternative: String {
        switch step {
        case .email: "Use a password instead"
        case .code: "Use another email"
        case .password: "Email me a code instead"
        }
    }

    private var ready: Bool {
        switch step {
        case .email: email.trimmed.contains("@")
        case .code: code.trimmed.count == 6
        case .password: email.trimmed.contains("@") && !password.isEmpty
        }
    }

    private func submit() {
        busy = true
        error = nil
        Task {
            error = await model.attempt {
                switch step {
                case .email:
                    try await model.api.requestCode(email: email.trimmed)
                    step = .code
                    focus = .code
                case .code:
                    try await model.api.verify(email: email.trimmed, code: code.trimmed)
                    try await model.signedIn()
                case .password:
                    try await model.api.logIn(email: email.trimmed, password: password)
                    try await model.signedIn()
                }
            }
            busy = false
        }
    }
}

private extension View {
    /// A white box with an edge, so it can't be taken for the greyed-out button below it.
    func signInBox() -> some View {
        padding(14)
            .background(Theme.card, in: .rect(cornerRadius: 14, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.muted.opacity(0.55)) }
    }
}
