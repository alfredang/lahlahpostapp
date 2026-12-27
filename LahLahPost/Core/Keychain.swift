import Foundation
import Security

/// The session, kept on this device only and readable after the first unlock.
struct SessionStore: Sendable {
    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.tertiaryinfotech.lahlahpost.session",
         kSecAttrAccount as String: Config.server.host() ?? "server"]
    }

    var token: String? {
        var q = query
        q[kSecReturnData as String] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func save(_ token: String?) {
        SecItemDelete(query as CFDictionary)
        guard let token else { return }
        var q = query
        q[kSecValueData as String] = Data(token.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
}

enum Config {
    static let server: URL = {
        #if DEBUG
        if DemoServer.isOn { return URL(string: "https://demo.invalid")! }
        if let s = ProcessInfo.processInfo.environment["LAHLAH_SERVER"], let u = URL(string: s) { return u }
        #endif
        return URL(string: "https://socialmediapost.tertiaryinfotech.com")!
    }()
    static let privacy = URL(string: "https://www.tertiaryinfotech.com/privacy")!
    static let terms = URL(string: "https://www.tertiaryinfotech.com/terms")!
    static let support = URL(string: "mailto:enquiry@tertiaryinfotech.com?subject=LahLah%20Post%20app")!
    static let callbackScheme = "lahlahpost"
}
