import GoogleSignIn
import UIKit

@MainActor
enum GoogleLogin {
    static func idToken() async throws -> String? {
        guard let clientID = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String,
              clientID.hasSuffix(".apps.googleusercontent.com"), !clientID.contains("$(") else {
            throw APIError.response(0, "Google-вход ещё не настроен для iOS. Используйте вход по почте.")
        }
        let scheme = clientID.split(separator: ".").reversed().joined(separator: ".")
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        guard types.contains(where: { ($0["CFBundleURLSchemes"] as? [String])?.contains(scheme) == true }) else {
            throw APIError.response(0, "Не настроен возврат из Google-входа. Используйте вход по почте.")
        }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard var presenter = scenes.first(where: { $0.activationState == .foregroundActive })?.windows.first(where: \.isKeyWindow)?.rootViewController else {
            throw APIError.response(0, "Не удалось открыть Google-вход. Попробуйте ещё раз.")
        }
        while let presented = presenter.presentedViewController { presenter = presented }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID,
            serverClientID: Bundle.main.object(forInfoDictionaryKey: "GIDServerClientID") as? String)
        do {
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
            guard let token = result.user.idToken?.tokenString else { throw APIError.response(0, "Google не вернул данные для входа.") }
            return token
        } catch let error as NSError where error.domain == kGIDSignInErrorDomain && error.code == -5 {
            return nil // Closing Google's account picker is a normal user action.
        }
    }
    static func handle(_ url: URL) { _ = GIDSignIn.sharedInstance.handle(url) }
    static func signOut() { GIDSignIn.sharedInstance.signOut() }
}
