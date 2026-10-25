import XCTest
@testable import DuelRushCore

final class LocalAccountIdentityTests: XCTestCase {
    private func token(_ payload: [String: String]) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: payload)
        let encoded = data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return "header.\(encoded).keychain-stored-signature"
    }
    func testStoredAccessTokenSelectsStableLocalAccountWithoutNetwork() throws {
        let id = UUID().uuidString
        XCTAssertEqual(LocalAccountIdentity.accountID(accessToken: try token(["id": id, "token_type": "access"])), id)
    }
    func testRefreshTokenOrArbitraryPathCannotSelectAnotherDirectory() throws {
        XCTAssertNil(LocalAccountIdentity.accountID(accessToken: try token(["id": UUID().uuidString, "token_type": "refresh"])))
        XCTAssertNil(LocalAccountIdentity.accountID(accessToken: try token(["id": "../another-account", "token_type": "access"])))
        XCTAssertNil(LocalAccountIdentity.accountID(accessToken: "invalid"))
        XCTAssertNil(LocalAccountIdentity.accountID(accessToken: nil))
    }
}
