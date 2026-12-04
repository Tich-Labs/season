import AuthenticationServices
import HotwireNative
import UIKit
import WebKit

/// Runs one native sign-in attempt:
/// 1. the WebView starts a transaction with the PKCE challenge (cookie set in the WebView);
/// 2. the system browser (ASWebAuthenticationSession) signs in with the provider;
/// 3. the callback returns a single-use ticket in the URL fragment;
/// 4. the WebView POSTs the ticket and PKCE verifier to /native/handoff.
/// The verifier lives only in this attempt and is dropped when it ends.
@MainActor
final class NativeSignInCoordinator: NSObject {
    private var session: ASWebAuthenticationSession?
    private let anchor = PresentationAnchor()

    /// Returns false if an attempt is already running or the request is invalid.
    @discardableResult
    func start(provider: String, screen: String, baseURL: URL, webView: WKWebView) -> Bool {
        guard session == nil, NativeSignInCore.providers.contains(provider) else { return false }

        let pkce = NativeSignInCore.makePKCE()
        Task { [weak self] in
            await self?.begin(pkce: pkce, provider: provider, screen: screen, baseURL: baseURL, webView: webView)
        }
        return true
    }

    private func begin(pkce: NativeSignInCore.PKCE, provider: String, screen: String, baseURL: URL, webView: WKWebView) async {
        guard await startTransaction(challenge: pkce.challenge, baseURL: baseURL, webView: webView) == true,
              let signInURL = NativeSignInCore.signInURL(base: baseURL, provider: provider, challenge: pkce.challenge, screen: screen)
        else {
            reload(webView, baseURL: baseURL, reason: "failed", screen: screen)
            return
        }

        let auth = ASWebAuthenticationSession(url: signInURL, callbackURLScheme: NativeSignInCore.callbackScheme) {
            [weak self] callbackURL, error in
            Task { @MainActor in
                self?.finish(callbackURL: callbackURL, error: error, pkce: pkce, screen: screen,
                             baseURL: baseURL, webView: webView)
            }
        }
        auth.presentationContextProvider = anchor
        auth.prefersEphemeralWebBrowserSession = false
        session = auth

        if !auth.start() {
            session = nil
            reload(webView, baseURL: baseURL, reason: "failed", screen: screen)
        }
    }

    /// Stores the transaction in the WebView's cookie store, through a same-origin request.
    private func startTransaction(challenge: String, baseURL: URL, webView: WKWebView) async -> Bool? {
        let script = """
            const r = await fetch(url, { credentials: 'same-origin', cache: 'no-store' });
            return r.status;
            """
        guard var components = URLComponents(url: baseURL.appending(path: "native/transaction"), resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.queryItems = [URLQueryItem(name: "code_challenge", value: challenge)]
        guard let url = components.url else { return nil }

        do {
            let status = try await webView.callAsyncJavaScript(script, arguments: ["url": url.absoluteString],
                                                              in: nil, contentWorld: .page)
            return (status as? NSNumber)?.intValue == 204
        } catch {
            return nil
        }
    }

    private func finish(callbackURL: URL?, error: Error?, pkce: NativeSignInCore.PKCE, screen: String,
                        baseURL: URL, webView: WKWebView) {
        session = nil

        if let asError = error as? ASWebAuthenticationSessionError, asError.code == .canceledLogin {
            reload(webView, baseURL: baseURL, reason: nil, screen: screen)
            return
        }
        guard error == nil, let callbackURL else {
            reload(webView, baseURL: baseURL, reason: "failed", screen: screen)
            return
        }

        switch NativeSignInCore.outcome(for: callbackURL) {
        case .ticket(let ticket):
            handoff(ticket: ticket, verifier: pkce.verifier, baseURL: baseURL, webView: webView)
        case .failed(let reason, let screen):
            reload(webView, baseURL: baseURL, reason: reason, screen: screen)
        case .cancelled:
            reload(webView, baseURL: baseURL, reason: nil, screen: screen)
        case .unrecognised:
            reload(webView, baseURL: baseURL, reason: "failed", screen: screen)
        }
    }

    /// POST handover: the request is made by the WebView itself, so the session cookie is
    /// set in the WebView's store. Nothing about the ticket goes into the URL.
    private func handoff(ticket: String, verifier: String, baseURL: URL, webView: WKWebView) {
        var request = URLRequest(url: baseURL.appending(path: "native/handoff"))
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = NativeSignInCore.handoffBody(ticket: ticket, verifier: verifier)
        webView.load(request)
    }

    /// Returns the WebView to a sign-in screen, with a localised reason when there is one.
    private func reload(_ webView: WKWebView, baseURL: URL, reason: String?, screen: String) {
        let path = screen == "registration" ? "registration/new" : "session/new"
        var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)
        if let reason { components?.queryItems = [URLQueryItem(name: "native_error", value: reason)] }
        if let url = components?.url {
            webView.load(URLRequest(url: url))
        }
    }
}

private final class PresentationAnchor: NSObject, ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
    }
}
