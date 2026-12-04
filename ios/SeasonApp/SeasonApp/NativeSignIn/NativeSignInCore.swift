import CryptoKit
import Foundation

// Pure sign-in logic: no UIKit, so it can be tested without a simulator.
// See docs/social-auth/ADR-001-native-authentication.md sections 20 and 22.

enum NativeSignInCore {
    static let callbackScheme = "com.onrender.seasonv2.rubynative"
    static let callbackURL = "\(callbackScheme)://native/callback"

    struct PKCE: Equatable {
        let verifier: String
        let challenge: String
    }

    /// RFC 7636: 43 to 128 unreserved characters. 32 random bytes encode to 43.
    static func makePKCE() -> PKCE {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        precondition(status == errSecSuccess, "system random source unavailable")
        let verifier = base64URL(Data(bytes))
        return PKCE(verifier: verifier, challenge: challenge(for: verifier))
    }

    /// S256: BASE64URL(SHA256(ASCII(verifier))).
    static func challenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    enum Outcome: Equatable {
        case ticket(String)
        case failed(reason: String, screen: String)
        case cancelled
        case unrecognised
    }

    /// Reads the fragment the server put on the callback URL.
    /// Accepted shapes: `#ticket=<43 chars>` or `#error=<reason>&screen=<login|registration>`.
    static func outcome(for url: URL) -> Outcome {
        guard url.scheme == callbackScheme, url.host == "native" else { return .unrecognised }
        let items = fragmentItems(url)
        if let ticket = items["ticket"] {
            return isTicket(ticket) ? .ticket(ticket) : .unrecognised
        }
        guard let reason = items["error"] else { return .unrecognised }
        if reason == "cancelled" { return .cancelled }
        let screen = items["screen"] == "registration" ? "registration" : "login"
        return .failed(reason: allowedReasons.contains(reason) ? reason : "failed", screen: screen)
    }

    static let allowedReasons: Set<String> = ["failed", "unconfirmed", "email_in_use"]

    static func isTicket(_ value: String) -> Bool {
        value.count == 43 && value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }

    static func fragmentItems(_ url: URL) -> [String: String] {
        guard let fragment = URLComponents(url: url, resolvingAgainstBaseURL: false)?.fragment else { return [:] }
        var result: [String: String] = [:]
        for pair in fragment.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1).map(String.init)
            if parts.count == 2 { result[parts[0]] = parts[1] }
        }
        return result
    }

    /// Form body for POST /native/handoff. Both values are percent-encoded.
    static func handoffBody(ticket: String, verifier: String) -> Data {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        func encode(_ value: String) -> String { value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "" }
        return Data("ticket=\(encode(ticket))&verifier=\(encode(verifier))".utf8)
    }

    /// The sign-in page URL on the app's own host.
    static func signInURL(base: URL, provider: String, challenge: String, screen: String) -> URL? {
        var components = URLComponents(url: base.appending(path: "native/sign_in/\(provider)"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "screen", value: screen)
        ]
        return components?.url
    }

    static let providers: Set<String> = ["google_oauth2", "facebook", "apple"]
}
