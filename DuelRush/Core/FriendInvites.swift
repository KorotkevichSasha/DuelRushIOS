import Foundation

struct FriendInvite: Decodable { let token: String; let url: String }
struct Inviter: Decodable { let username: String }

enum FriendInviteLink {
    static func token(from value: String) -> String? {
        guard let url = URL(string: value.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "https", url.host == "duelrush-api-2026.onrender.com",
              url.user == nil, url.password == nil, url.port == nil, url.query == nil, url.fragment == nil,
              url.path.hasPrefix("/invite/") else { return nil }
        let token = String(url.path.dropFirst("/invite/".count))
        guard token.range(of: "^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$", options: .regularExpression) != nil else { return nil }
        return token
    }
}
