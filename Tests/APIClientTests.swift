import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import DuelRushCore

private final class MockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (Int, Data))?
    static let lock = NSLock()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do {
            Self.lock.lock()
            let handler = Self.handler
            Self.lock.unlock()
            let (status, data) = try XCTUnwrap(handler)(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() { }
}

@MainActor
private final class MemoryVault: TokenVault {
    var tokens: Tokens?
    var saves = 0
    var clears = 0
    func read() throws -> Tokens? { tokens }
    func save(_ tokens: Tokens) throws { self.tokens = tokens; saves += 1 }
    func clear() throws { tokens = nil; clears += 1 }
}

final class APIClientTests: XCTestCase {
    @MainActor
    private func client(_ handler: @escaping (URLRequest) throws -> (Int, Data)) throws -> (APIClient, MemoryVault) {
        MockURLProtocol.lock.lock(); MockURLProtocol.handler = handler; MockURLProtocol.lock.unlock()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let vault = MemoryVault()
        vault.tokens = try JSONDecoder().decode(Tokens.self, from: Data(#"{"accessToken":"old","refreshToken":"refresh"}"#.utf8))
        let api = APIClient(baseURL: URL(string: "https://example.invalid")!, session: URLSession(configuration: configuration), vault: vault)
        try api.restore()
        return (api, vault)
    }

    @MainActor
    func testPendingDuelResultAndChallengeAcceptNoContent() async throws {
        let (api, _) = try client { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertTrue(request.url!.path.hasSuffix("/result") || request.url!.path.hasSuffix("/duel"))
            return (204, Data())
        }
        let result: DuelResult? = try await api.optional("duels/one/result")
        let found: DuelFound? = try await api.optional("duels/challenges/one/duel")
        XCTAssertNil(result)
        XCTAssertNil(found)
    }

    @MainActor
    func testChatEncodesReactionAsBooleanAndPreservesUnicode() async throws {
        let (api, _) = try client { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
            let data: Data
            if let body = request.httpBody { data = body }
            else if let stream = request.httpBodyStream {
                stream.open(); defer { stream.close() }
                var collected = Data(), buffer = [UInt8](repeating: 0, count: 1024)
                while stream.hasBytesAvailable {
                    let count = stream.read(&buffer, maxLength: buffer.count)
                    if count <= 0 { break }; collected.append(contentsOf: buffer.prefix(count))
                }
                data = collected
            } else { XCTFail("Missing body"); return (500, Data()) }
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            XCTAssertEqual(json["text"] as? String, "👋")
            XCTAssertEqual(json["reaction"] as? Bool, true)
            return (200, Data(#"{"id":1,"senderId":"own","text":"👋","reaction":true,"createdAt":"2026-10-25T12:00:00"}"#.utf8))
        }
        let result: DuelChatMessage = try await api.postJSON("duels/one/chat", data: JSONEncoder().encode(DuelChatRequest(text: "👋", reaction: true)))
        XCTAssertEqual(result.text, "👋")
        XCTAssertTrue(result.reaction)
    }

    @MainActor
    func testUnauthorizedRequestRefreshesOnceAndReplaysWithNewToken() async throws {
        let lock = NSLock()
        var refreshes = 0
        let (api, vault) = try client { request in
            if request.url?.path == "/auth/refresh-token" {
                lock.lock(); refreshes += 1; lock.unlock()
                return (200, Data(#"{"accessToken":"new","refreshToken":"next"}"#.utf8))
            }
            if request.value(forHTTPHeaderField: "Authorization") == "Bearer old" { return (401, Data("{}".utf8)) }
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer new")
            return (200, Data(#"{"message":"ok"}"#.utf8))
        }
        async let first: MessageResponse = api.call("first")
        async let second: MessageResponse = api.call("second")
        let messages = try await (first, second)
        XCTAssertEqual(messages.0.message, "ok")
        XCTAssertEqual(messages.1.message, "ok")
        XCTAssertEqual(refreshes, 1)
        XCTAssertEqual(vault.tokens?.accessToken, "new")
    }

    @MainActor
    func testRefreshNetworkErrorPreservesPersistedSession() async throws {
        let (api, vault) = try client { request in
            if request.url?.path == "/auth/refresh-token" { throw URLError(.notConnectedToInternet) }
            return (401, Data("{}".utf8))
        }
        do { let _: MessageResponse = try await api.call("profile"); XCTFail("Expected network failure") }
        catch { XCTAssertEqual((error as? URLError)?.code, .notConnectedToInternet) }
        XCTAssertEqual(vault.tokens?.accessToken, "old")
        XCTAssertEqual(vault.clears, 0)
    }

    @MainActor
    func testRejectedRefreshClearsSessionAndSignalsLogout() async throws {
        let (api, vault) = try client { _ in (401, Data(#"{"message":"expired"}"#.utf8)) }
        var expired = false
        api.onSessionExpired = { expired = true }
        do { let _: MessageResponse = try await api.call("profile"); XCTFail("Expected expired session") }
        catch { XCTAssertTrue(error is APIError) }
        XCTAssertNil(api.tokens)
        XCTAssertNil(vault.tokens)
        XCTAssertTrue(expired)
    }

    @MainActor
    func testBodyUsesJSONAndQueryEscapesReservedCharacters() async throws {
        let (api, _) = try client { request in
            let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems
            XCTAssertEqual(query?.first?.value, "a&b + c")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
            let encoded: Data
            if let data = request.httpBody { encoded = data }
            else {
                let stream = try XCTUnwrap(request.httpBodyStream)
                stream.open(); defer { stream.close() }
                var data = Data(), buffer = [UInt8](repeating: 0, count: 1024)
                while stream.hasBytesAvailable {
                    let count = stream.read(&buffer, maxLength: buffer.count)
                    guard count > 0 else { break }
                    data.append(contentsOf: buffer.prefix(count))
                }
                encoded = data
            }
            let body = try JSONDecoder().decode([String: String].self, from: encoded)
            XCTAssertEqual(body["username"], "user@example.com")
            return (200, Data(#"{"message":"ok"}"#.utf8))
        }
        let _: MessageResponse = try await api.call("auth/sign-in", method: "POST", query: ["query": "a&b + c"], body: ["username": "user@example.com"], authenticated: false)
    }

    @MainActor
    func testDeleteAcceptsNoContentResponse() async throws {
        let (api, _) = try client { request in
            XCTAssertEqual(request.httpMethod, "DELETE")
            return (204, Data())
        }
        try await api.empty("users/me", method: "DELETE")
    }

    @MainActor
    func testRemoteAvatarNeverSendsTokensToAnotherHost() async throws {
        let (api, _) = try client { _ in XCTFail("Must not send a request"); return (200, Data()) }
        do { _ = try await api.avatarData(at: URL(string: "https://evil.invalid/users/avatar/id")!); XCTFail("Expected rejection") }
        catch { XCTAssertTrue(error is APIError) }
    }
}
