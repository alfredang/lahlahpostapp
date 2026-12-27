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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                LogoMark(size: 64)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Post everywhere at once").font(.largeTitle.bold())
                    Text("Videos for YouTube, TikTok and Instagram. Posts for Facebook, LinkedIn and Instagram that AI can write for you.").font(.title3).foregroundStyle(.secondary)
                }
                if let notice = model.signInNotice { Text(notice).font(.callout) }

                VStack(alignment: .leading, spacing: 14) {
                    if step == .code {
                        Text("We sent a 6-digit code to \(email.trimmed).")
                        TextField("6-digit code", text: $code)
                            .keyboardType(.numberPad).textContentType(.oneTimeCode)
                            .font(.title2.monospacedDigit()).focused($focus, equals: .code).inputBox()
                            .accessibilityIdentifier("code")
                    } else {
                        TextField("Email", text: $email)
                            .keyboardType(.emailAddress).textContentType(.username)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .focused($focus, equals: .email).inputBox()
                            .accessibilityIdentifier("email")
                        if step == .password {
                            SecureField("Password", text: $password)
                                .textContentType(.password).focused($focus, equals: .password).inputBox()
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

                Text("New here? Signing in with a code makes your account. By continuing you agree to the [Terms](\(Config.terms.absoluteString)) and [Privacy Policy](\(Config.privacy.absoluteString)).")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(24)
            .padding(.top, 32)
            .readable()
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background)
        .onChange(of: code) { _, new in if new.count == 6 && !busy { submit() } }
    }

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
