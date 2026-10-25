import Foundation

enum LocalAccountIdentity {
    /// Selects only a local journal directory from a token already kept in Keychain.
    /// This does NOT verify JWT signatures, grant server access, or authorize a purchase.
    static func accountID(accessToken: String?) -> String? {
        guard let accessToken, accessToken.utf8.count < 20_000 else { return nil }
        let parts = accessToken.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, !parts[2].isEmpty else { return nil }
        var payload = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard let data = Data(base64Encoded: payload),
              let claims = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              claims["token_type"] as? String == "access",
              let id = claims["id"] as? String, UUID(uuidString: id) != nil else { return nil }
        return id
    }
}
