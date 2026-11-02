import XCTest
@testable import DuelRushCore

final class LocalizationAndMatchmakingTests: XCTestCase {
    func testBoundedFallbackRunsBeforeServerTimeout() {
        XCTAssertEqual(MatchmakingTiming.fallbackDelay(25), 23)
        XCTAssertEqual(MatchmakingTiming.fallbackDelay(5), 3)
        XCTAssertEqual(MatchmakingTiming.fallbackDelay(nil), 23)
        XCTAssertEqual(MatchmakingTiming.fallbackDelay(-1), 23)
        XCTAssertEqual(MatchmakingTiming.fallbackDelay(121), 23)
        XCTAssertEqual(MatchmakingTiming.fallbackSeconds(120), 120)
    }

    func testEstimateMatchesAndroidContract() throws {
        let raw = #"{"difficulty":"MEDIUM","averageWaitSeconds":12,"waitingPlayers":2,"botFallbackSeconds":25}"#
        let estimate = try JSONDecoder().decode(MatchmakingEstimate.self, from: Data(raw.utf8))
        XCTAssertEqual(estimate.averageWaitSeconds, 12)
        XCTAssertEqual(estimate.waitingPlayers, 2)
        XCTAssertEqual(MatchmakingTiming.fallbackDelay(estimate.botFallbackSeconds), 23)
    }

    func testLanguageResolutionSupportsRegionalVariantsAndUnsupportedDevices() {
        XCTAssertEqual(AppLanguage.resolved("system", preferred: ["pt-BR"]), "pt")
        XCTAssertEqual(AppLanguage.resolved("system", preferred: ["tr_TR"]), "tr")
        XCTAssertEqual(AppLanguage.resolved("system", preferred: ["de-DE", "ru-BY"]), "ru")
        XCTAssertEqual(AppLanguage.resolved("system", preferred: ["de-DE"]), "en")
        XCTAssertEqual(AppLanguage.resolved("es", preferred: ["ru"]), "es")
        XCTAssertEqual(AppLanguage.resolved("invalid", preferred: ["en-US"]), "en")
    }

    func testLocalizationKeepsUserArgumentsLiteralWhenReordering() {
        let message: LocalizationMessage = "Игрок \("name {1}"): \(42)"
        XCTAssertEqual(message.key, "Игрок {0}: {1}")
        XCTAssertEqual(L10n.render("{1} points · {0}", arguments: message.arguments), "42 points · name {1}")
        XCTAssertEqual(L10n.render("Unknown {2}", arguments: ["one"]), "Unknown {2}")
    }

    func testReviewGradesMatchSharedServerQualityValues() {
        XCTAssertEqual(WordReviewGrade.allCases.map(\.rawValue), [1, 3, 5])
    }
}
