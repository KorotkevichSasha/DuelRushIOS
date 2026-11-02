import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum AppConfig {
    static let apiURL = URL(string: "https://duelrush-api-2026.onrender.com")!
    static let privacyURL = URL(string: "https://duelrush-admin-2026.onrender.com/privacy")!
    static let supportURL = URL(string: "mailto:duelrush.app@gmail.com")!
    // Keep disabled until the separate Apple server contract is implemented and sandbox-tested.
    static let applePurchasesEnabled = false
    #if DEBUG
    static let commercePreviewEnabled = true
    #else
    static let commercePreviewEnabled = false
    #endif
    static let appleProductIDs = ["gold_100", "gold_550", "gold_1200", "unlimited_energy_monthly"]
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let subscriptionsURL = URL(string: "https://apps.apple.com/account/subscriptions")!

    static func mediaURL(_ value: String?) -> URL? {
        guard let value, !value.isEmpty,
              let url = URL(string: value, relativeTo: apiURL)?.absoluteURL,
              url.scheme == "https", url.host == apiURL.host else { return nil }
        return url
    }
}

enum APIError: LocalizedError {
    case unauthorized, response(Int, String), invalidResponse, emptyQuestions
    var errorDescription: String? {
        switch self {
        case .unauthorized: return L10n.text("Сеанс завершён. Войдите снова.")
        case .response(_, let message): return message
        case .invalidResponse: return L10n.text("Сервер вернул неожиданный ответ. Попробуйте позже.")
        case .emptyQuestions: return L10n.text("В этом упражнении пока нет заданий.")
        }
    }
}

@MainActor
final class APIClient {
    private let session: URLSession
    private let vault: any TokenVault
    private let baseURL: URL
    private(set) var tokens: Tokens?
    private var refreshTask: Task<Tokens, Error>?
    private var generation = UUID()
    var onSessionExpired: (() -> Void)?

    init(baseURL: URL = AppConfig.apiURL, session: URLSession? = nil, vault: any TokenVault) {
        self.baseURL = baseURL
        self.vault = vault
        if let session { self.session = session }
        else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 30
            config.timeoutIntervalForResource = 60
            self.session = URLSession(configuration: config)
        }
    }

    func restore() throws { tokens = try vault.read() }
    func setTokens(_ value: Tokens) throws {
        try vault.save(value)
        tokens = value
    }
    func signOut() throws {
        try vault.clear()
        generation = UUID()
        refreshTask?.cancel()
        refreshTask = nil
        tokens = nil
    }

    func accessToken() async throws -> String {
        // Always refresh before opening a long-lived WebSocket, avoiding an expired JWT handshake.
        try await refresh().accessToken
    }

    private func refresh() async throws -> Tokens {
        if let task = refreshTask { return try await task.value }
        guard let previous = tokens else { throw APIError.unauthorized }
        let currentGeneration = generation
        let task = Task { () throws -> Tokens in
            let value: Tokens = try await self.call("auth/refresh-token", method: "POST",
                body: ["refreshToken": previous.refreshToken], authenticated: false)
            try Task.checkCancellation()
            guard self.generation == currentGeneration else { throw APIError.unauthorized }
            try self.setTokens(value)
            return value
        }
        refreshTask = task
        defer { if generation == currentGeneration { refreshTask = nil } }
        do { return try await task.value }
        catch {
            if case APIError.response(let status, _) = error, status == 401 || status == 403 {
                try signOut()
                onSessionExpired?()
                throw APIError.unauthorized
            }
            throw error
        }
    }

    func call<T: Decodable>(_ path: String, method: String = "GET", query: [String: String] = [:],
                            body: [String: String]? = nil, authenticated: Bool = true) async throws -> T {
        let data = try await raw(path, method: method, query: query,
            data: body.map { try JSONEncoder().encode($0) }, authenticated: authenticated)
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw APIError.invalidResponse }
    }

    func empty(_ path: String, method: String = "POST", query: [String: String] = [:],
               body: [String: String]? = nil, data: Data? = nil, authenticated: Bool = true) async throws {
        _ = try await raw(path, method: method, query: query,
            data: try data ?? body.map { try JSONEncoder().encode($0) }, authenticated: authenticated)
    }

    // Accepted invitations and duel results return HTTP 204 while still pending.
    func optional<T: Decodable>(_ path: String) async throws -> T? {
        let data = try await raw(path, method: "GET", query: [:], data: nil, authenticated: true)
        if data.isEmpty { return nil }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw APIError.invalidResponse }
    }

    func postJSON<T: Decodable>(_ path: String, data: Data) async throws -> T {
        let response = try await raw(path, method: "POST", query: [:], data: data, authenticated: true)
        do { return try JSONDecoder().decode(T.self, from: response) }
        catch { throw APIError.invalidResponse }
    }

    func uploadAvatar(_ image: Data) async throws -> Profile {
        let boundary = "DuelRush-\(UUID().uuidString)"
        var body = Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"avatar.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8)
        body.append(image)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        let data = try await raw("users/profile/avatar", method: "POST", query: [:], data: body,
            authenticated: true, contentType: "multipart/form-data; boundary=\(boundary)")
        return try JSONDecoder().decode(Profile.self, from: data)
    }

    func avatarData(at url: URL) async throws -> Data {
        guard url.scheme == "https", url.host == baseURL.host, url.path.hasPrefix("/users/avatar/") else {
            throw APIError.invalidResponse
        }
        return try await raw(String(url.path.dropFirst()), method: "GET", query: [:], data: nil, authenticated: true)
    }

    private func raw(_ path: String, method: String, query: [String: String], data: Data?,
                     authenticated: Bool, retry: Bool = true, contentType: String = "application/json") async throws -> Data {
        let requestGeneration = generation
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) } }
        var request = URLRequest(url: components.url!)
        request.httpMethod = method
        request.httpBody = data
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if data != nil { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        if authenticated {
            guard let tokens else { throw APIError.unauthorized }
            request.setValue("Bearer \(tokens.accessToken)", forHTTPHeaderField: "Authorization")
        }
        let (responseData, response) = try await session.data(for: request)
        if authenticated && requestGeneration != generation { throw APIError.unauthorized }
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        if http.statusCode == 401 && authenticated && retry {
            // Another request may have already refreshed the token while this request was in flight.
            if request.value(forHTTPHeaderField: "Authorization") == tokens.map({ "Bearer \($0.accessToken)" }) {
                _ = try await refresh()
            }
            return try await raw(path, method: method, query: query, data: data, authenticated: true, retry: false, contentType: contentType)
        }
        if http.statusCode == 401 && authenticated && !retry {
            try signOut()
            onSessionExpired?()
            throw APIError.unauthorized
        }
        guard (200..<300).contains(http.statusCode) else {
            let json = (try? JSONSerialization.jsonObject(with: responseData)) as? [String: Any]
            let message = json?["message"] as? String ?? L10n.text("Запрос не выполнен (\(http.statusCode)).")
            throw APIError.response(http.statusCode, message)
        }
        return responseData
    }
}
