import XCTest
@testable import DuelRushCore

final class FeatureParityTests: XCTestCase {
    private func question(options: [String] = ["was", "were", "are"], answers: [String] = ["were"], text: String = "We ___ at home yesterday.") -> Question {
        Question(id: "q1", difficulty: "EASY", type: "FILL_IN_CHOICE", questionText: text, options: options, correctAnswers: answers, audioUrl: nil)
    }

    func testThreeChoiceOptionsBecomeFourWithoutDuplicateOrCorrectDistractor() {
        let q = question(options: ["at", "by", "was"], answers: ["never"])
        XCTAssertEqual(QuestionPresentation.options(q), ["at", "by", "was", "another"])
        XCTAssertEqual(QuestionPresentation.options(question(options: ["a", "b"])), ["a", "b"])
        XCTAssertEqual(QuestionPresentation.options(question(options: ["at", "by", "was"], answers: ["never", "another", "having"])).count, 3)
    }

    func testHumanPreparationAndBotPreparationUseActualOpponent() throws {
        let raw = #"{"duel":{"id":"d","player1":{"userId":"one","username":"One","points":0,"virtualPlayer":false},"player2":{"userId":"two","username":"Bot","points":0,"virtualPlayer":true},"questions":[]},"opponentId":"two","difficulty":"EASY","durationMillis":180000,"friendChallenge":false}"#
        let bot = try JSONDecoder().decode(DuelFound.self, from: Data(raw.utf8))
        XCTAssertEqual(DuelPreparation.seconds(for: bot), 3)
        let human = try JSONDecoder().decode(DuelFound.self, from: Data(raw.replacingOccurrences(of: #""opponentId":"two""#, with: #""opponentId":"one""#).utf8))
        XCTAssertEqual(DuelPreparation.seconds(for: human), 3)
        let date = Date(timeIntervalSince1970: 100)
        XCTAssertEqual(DuelPreparation.remaining(until: date.addingTimeInterval(2.1), now: date), 3)
        XCTAssertEqual(DuelPreparation.remaining(until: date, now: date.addingTimeInterval(1)), 0)
        XCTAssertEqual(DuelPreparation.elapsed(since: date.addingTimeInterval(3), now: date), 0)
    }

    func testOldResultStillDecodesAndNewBonusesSurviveRoundTrip() throws {
        let old = #"{"player1Score":5,"player2Score":3,"winner":"One","goldAwarded":12,"ratingDelta":10,"leagueId":"EMBER","leaguePromoted":false,"experienceAwarded":30,"newLevel":2}"#
        let result = try JSONDecoder().decode(DuelResult.self, from: Data(old.utf8))
        XCTAssertNil(result.levelBonusGold)
        XCTAssertNil(result.duelId)
        let newer = String(old.dropLast()) + #","leagueBonusGold":100,"levelBonusGold":25,"previousLevel":1,"levelPromoted":true,"previousMaxRushCharges":4,"newMaxRushCharges":5,"rewardMultiplierApplied":true}"#
        let promoted = try JSONDecoder().decode(DuelResult.self, from: Data(newer.utf8))
        let restored = try JSONDecoder().decode(DuelResult.self, from: JSONEncoder().encode(promoted))
        XCTAssertEqual(restored.levelBonusGold, 25)
        XCTAssertEqual(restored.newMaxRushCharges, 5)
        XCTAssertEqual(restored.rewardMultiplierApplied, true)
    }

    func testChatUnreadExcludesOwnMessagesAndPreviouslyReadMessages() {
        let messages = [DuelChatMessage(id: 1, senderId: "other", text: "👋", reaction: true, createdAt: ""),
                        DuelChatMessage(id: 2, senderId: "own", text: "Hi", reaction: false, createdAt: ""),
                        DuelChatMessage(id: 3, senderId: "other", text: "Hello", reaction: false, createdAt: "")]
        XCTAssertEqual(ChatRules.unread(messages, ownID: "own", lastReadID: 1), 1)
        XCTAssertEqual(ChatRules.unread(messages, ownID: "own", lastReadID: 3), 0)
        XCTAssertFalse(ChatRules.unlocked(-1, mask: 15))
        XCTAssertFalse(ChatRules.unlocked(4, mask: 15))
        XCTAssertTrue(ChatRules.unlocked(2, mask: 4))
    }

    func testChatValidationMatchesServerUTF16LimitAndRemovesControls() {
        XCTAssertEqual(ChatRules.clean(" \u{200B}Hello\n\t world "), "Hello world")
        XCTAssertFalse(ChatRules.valid(" \n "))
        XCTAssertTrue(ChatRules.valid(String(repeating: "a", count: 280)))
        XCTAssertFalse(ChatRules.valid(String(repeating: "a", count: 281)))
        XCTAssertFalse(ChatRules.valid(String(repeating: "😀", count: 141)))
        XCTAssertEqual(ChatRules.limit(String(repeating: "😀", count: 141)), String(repeating: "😀", count: 140))
        XCTAssertTrue(ChatRules.valid(ChatRules.limit(String(repeating: "😀", count: 141))))
        XCTAssertEqual(ChatRules.limit("👨‍👩‍👧‍👦", maximumUnits: 2), "")
        XCTAssertEqual(ChatRules.clean("shit"), "****")
    }

    func testDemoPurchaseIsIdempotentAndReactionCannotSpendTwice() throws {
        var wallet = CommercePreview()
        let transactionID = UUID()
        wallet.purchase(.gold100, transactionID: transactionID)
        wallet.purchase(.gold100, transactionID: transactionID)
        XCTAssertEqual(wallet.gold, 400)
        XCTAssertTrue(wallet.unlockReaction(0))
        XCTAssertTrue(wallet.unlockReaction(0))
        XCTAssertEqual(wallet.gold, 250)
        XCTAssertTrue(wallet.unlockReaction(1))
        XCTAssertFalse(wallet.unlockReaction(2))
        XCTAssertEqual(wallet.gold, 100)
        let restored = try JSONDecoder().decode(CommercePreview.self, from: JSONEncoder().encode(wallet))
        XCTAssertEqual(restored, wallet)
        XCTAssertFalse(wallet.unlockReaction(99))
    }

    func testDemoSubscriptionCanExpireWithoutChangingOtherBalances() {
        var wallet = CommercePreview()
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        wallet.purchase(.monthly, now: now)
        XCTAssertTrue(wallet.subscribed(at: now))
        XCTAssertFalse(wallet.subscribed(at: now.addingTimeInterval(40 * 86400)))
        wallet.expireSubscription()
        XCTAssertFalse(wallet.subscribed(at: now))
        XCTAssertEqual(wallet.gold, 300)
    }

    func testInvitesRejectForeignHostsAndUnexpectedPaths() {
        let token = "b125ea9a-67b0-438a-a451-810a3e6c8954"
        let link = "https://duelrush-api-2026.onrender.com/invite/" + token
        XCTAssertEqual(FriendInviteLink.token(from: link), token)
        XCTAssertNil(FriendInviteLink.token(from: link + "/extra"))
        XCTAssertNil(FriendInviteLink.token(from: link.replacingOccurrences(of: "https", with: "http")))
        XCTAssertNil(FriendInviteLink.token(from: link.replacingOccurrences(of: "onrender.com", with: "onrender.com.evil.invalid")))
        XCTAssertNil(FriendInviteLink.token(from: link + "?token=other"))
    }

    func testContractionsAndHintsMatchAndroidWithoutRevealingAnswer() {
        XCTAssertTrue(AnswerEvaluator.matches(question(answers: ["I am ready"]), answer: "I’m ready!"))
        XCTAssertTrue(AnswerEvaluator.matches(question(answers: ["I cannot go"]), answer: "I can't go"))
        XCTAssertFalse(AnswerEvaluator.matches(question(answers: ["He is ready"]), answer: "He's ready"))
        let q = question(text: "We ___ at home. (подсказка: Past Simple)")
        XCTAssertEqual(QuestionPresentation.prompt(q).text, "We ___ at home.")
        XCTAssertEqual(QuestionPresentation.prompt(q).hint, "Past Simple")
        XCTAssertNil(QuestionPresentation.prompt(question(text: "We ___. (подсказка: were)")).hint)
    }
}
