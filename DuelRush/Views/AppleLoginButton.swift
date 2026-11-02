import SwiftUI
import AuthenticationServices
import CryptoKit
import Security

struct AppleLoginButton: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var colorScheme
    @State private var rawNonce: String?
    @State private var requestState: String?
    @State private var authorizing = false

    var body: some View {
        let _ = interfaceLanguage
        SignInWithAppleButton(.continue) { request in
            var bytes = [UInt8](repeating: 0, count: 32)
            guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
                rawNonce = nil; requestState = nil
                state.error = L10n.text("Не удалось подготовить безопасный вход. Попробуйте ещё раз.")
                return
            }
            let nonce = bytes.map { String(format: "%02x", $0) }.joined()
            rawNonce = nonce; requestState = UUID().uuidString; authorizing = true
            request.requestedScopes = [.fullName, .email]
            request.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
            request.state = requestState
        } onCompletion: { result in
            authorizing = false
            let nonce = rawNonce; let expectedState = requestState
            rawNonce = nil; requestState = nil
            switch result {
            case .success(let authorization):
                guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                      let nonce, let expectedState, credential.state == expectedState,
                      let data = credential.identityToken, let token = String(data: data, encoding: .utf8) else {
                    state.error = L10n.text("Apple не вернул данные для безопасного входа. Попробуйте ещё раз.")
                    return
                }
                let name = credential.fullName.map { PersonNameComponentsFormatter().string(from: $0) } ?? ""
                state.perform {
                    let tokens: Tokens = try await state.api.call("auth/apple", method: "POST",
                        body: ["idToken": token, "nonce": nonce, "displayName": name], authenticated: false)
                    try await state.authenticate(tokens)
                }
            case .failure(let error):
                if let appleError = error as? ASAuthorizationError, appleError.code == .canceled { return }
                state.error = error.localizedDescription
            }
        }
        .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
        .frame(height: 50).clipShape(RoundedRectangle(cornerRadius: 14))
        .disabled(state.busy || authorizing)
        .accessibilityLabel(L10n.text("Продолжить с Apple"))
    }
}
