import HotwireNative
import WebKit

/// Receives "start" from a social sign-in button (native-sign-in Stimulus controller)
/// and starts the system-browser sign-in for that provider.
final class NativeSignInComponent: BridgeComponent {
    override class var name: String { "native-sign-in" }

    private let coordinator = NativeSignInCoordinator()

    override func onReceive(message: Message) {
        guard message.event == "start", let data: StartData = message.data() else { return }
        guard let webView = delegate?.webView else { return }

        Task { @MainActor in
            coordinator.start(provider: data.provider, screen: data.screen ?? "login", baseURL: baseURL, webView: webView)
        }
    }

    private struct StartData: Decodable {
        let provider: String
        let screen: String?
    }
}
