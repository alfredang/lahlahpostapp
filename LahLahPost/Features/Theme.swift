import SwiftUI

/// The LahLah family look: warm paper, dark ink and one ember accent, with white cards.
enum Theme {
    static let background = Color("Background")
    static let card = Color("Card")
    /// The brand ember, for button fills. Its text is dark ink: white is too faint on it.
    static let ember = Color(red: 0.910, green: 0.455, blue: 0.231)     // #E8743B
    static let onEmber = Color(red: 0.110, green: 0.106, blue: 0.098)   // #1C1B19
    /// A deeper ember that carries white text in light and dark.
    static let solid = Color(red: 0.698, green: 0.290, blue: 0.094)     // #B24A18
}

/// How the app looks. Light unless the user says otherwise, whatever the phone is set to.
enum ThemeChoice: String, CaseIterable, Identifiable {
    case light, dark, system
    static let key = "theme"
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var scheme: ColorScheme? {
        switch self {
        case .light: .light
        case .dark: .dark
        case .system: nil
        }
    }
}

/// The logo: a paper plane inside an ember ring, as on the app icon.
struct LogoMark: View {
    var size: CGFloat = 44
    var body: some View {
        Image("Plane").renderingMode(.template).resizable().scaledToFit().frame(width: size * 0.5)
            .foregroundStyle(Theme.onEmber)
            .frame(width: size, height: size)
            .background(.white, in: Circle())
            .overlay { Circle().strokeBorder(Theme.ember, lineWidth: max(1.5, size * 0.07)) }
            .accessibilityHidden(true)
    }
}

struct NetworkIcon: View {
    let platform: String
    var size: CGFloat = 24
    var body: some View {
        Group {
            if let n = Network(rawValue: platform) { Image(n.rawValue).resizable().scaledToFit() }
            else { Image(systemName: "dot.radiowaves.left.and.right").resizable().scaledToFit().foregroundStyle(.secondary) }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct Card<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let title { Text(title).font(.headline).accessibilityAddTraits(.isHeader) }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.card, in: .rect(cornerRadius: 20, style: .continuous))
    }
}

/// A menu with its name beside it; outside a Form a plain Picker hides its name.
struct Choice<Value: Hashable, Options: View>: View {
    let title: String
    @Binding var selection: Value
    @ViewBuilder var options: Options
    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Picker(title, selection: $selection) { options }.labelsHidden()
        }
    }
}

struct PrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(enabled ? Theme.onEmber : Color.secondary)
            .background(enabled ? AnyShapeStyle(Theme.ember) : AnyShapeStyle(Color.secondary.opacity(0.18)), in: .rect(cornerRadius: 16, style: .continuous))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

extension View {
    /// Text boxes that read as boxes on both card colours.
    func inputBox() -> some View {
        padding(12).background(Color.secondary.opacity(0.1), in: .rect(cornerRadius: 12, style: .continuous))
    }
    /// Keeps lines readable on iPad.
    func readable() -> some View { frame(maxWidth: 640).frame(maxWidth: .infinity) }
    func errorAlert(_ message: Binding<String?>) -> some View {
        alert("That didn't work", isPresented: Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(message.wrappedValue ?? "") }
    }
}
