import XCTest
@testable import DuelRushCore

final class CoreTests: XCTestCase {
    private func question(_ type: String = "FILL_IN_INPUT", answers: [String] = ["She walks slowly."]) -> Question {
        Question(id: "q1", difficulty: "EASY", type: type, questionText: "Translate", options: [], correctAnswers: answers, audioUrl: nil)
    }

    func testUnicodeAndPunctuationNormalizeWithoutDroppingLetters() {
        XCTAssertEqual(AnswerEvaluator.normalize("  ПРИВЕТ,   world! 42 "), "привет world 42")
        XCTAssertEqual(AnswerEvaluator.normalize("It's nice."), "it's nice")
    }
    func testAllAlternativeCorrectAnswersAreAccepted() {
        let q = question(answers: ["Hello", "Hi there"])
        XCTAssertTrue(AnswerEvaluator.matches(q, answer: " HI, there! "))
        XCTAssertFalse(AnswerEvaluator.matches(q, answer: "Hi"))
    }
    func testSentenceAllowsMovableAdverbsButPreservesSubjectAndVerbOrder() {
        let q = question("SENTENCE_CONSTRUCTION")
        XCTAssertTrue(AnswerEvaluator.matches(q, answer: "Slowly she walks"))
        XCTAssertFalse(AnswerEvaluator.matches(q, answer: "Walks slowly she"))
        XCTAssertFalse(AnswerEvaluator.matches(q, answer: "She walks"))
    }
    func testOnlyEarlyLikelyAreNotMovableAdverbs() {
        let q = question("SENTENCE_CONSTRUCTION", answers: ["She arrives early"])
        XCTAssertFalse(AnswerEvaluator.matches(q, answer: "Early she arrives"))
    }
    func testQuizCannotDoubleCountAnAnswerOrAdvanceBeforeCheck() {
        var engine = QuizEngine(questions: [question(answers: ["one"]), question(answers: ["two"])])
        engine.advance()
        XCTAssertEqual(engine.index, 0)
        engine.check("one"); engine.check("one")
        XCTAssertEqual(engine.correctCount, 1)
        XCTAssertEqual(engine.answers.count, 1)
        engine.advance(); engine.check("two"); engine.advance()
        XCTAssertTrue(engine.allCorrect)
        engine.check("two"); engine.advance()
        XCTAssertEqual(engine.correctCount, 2)
    }
    func testFeedbackKeepsCurrentQuestionUntilExplicitNextAcrossDifferentOptionCounts() {
        let first = Question(id: "four", difficulty: "EASY", type: "FILL_IN_CHOICE", questionText: "First",
                             options: ["a", "b", "c", "d"], correctAnswers: ["d"], audioUrl: nil)
        let second = Question(id: "two", difficulty: "EASY", type: "FILL_IN_CHOICE", questionText: "Second",
                              options: ["yes", "no"], correctAnswers: ["yes"], audioUrl: nil)
        var engine = QuizEngine(questions: [first, second])
        engine.check("a")
        XCTAssertEqual(engine.current?.id, "four")
        XCTAssertEqual(engine.current?.options.count, 4)
        XCTAssertTrue(engine.checked)
        XCTAssertFalse(engine.lastCorrect)
        engine.check("d") // A late selection cannot replace an already checked answer.
        XCTAssertEqual(engine.answers.first?.submittedAnswer, "a")
        engine.advance()
        XCTAssertEqual(engine.current?.id, "two")
        XCTAssertEqual(engine.current?.options.count, 2)
        XCTAssertFalse(engine.checked)
        engine.check("yes")
        XCTAssertTrue(engine.lastCorrect)
        XCTAssertFalse(engine.finished) // The final answer also gets a feedback screen.
        engine.advance()
        XCTAssertTrue(engine.finished)
        XCTAssertEqual(engine.correctCount, 1)
        XCTAssertEqual(engine.answers.count, 2)
    }

    func testDeadlinePreservesCheckedAnswerAndPadsOnlyMissingAnswers() {
        var engine = QuizEngine(questions: [question(answers: ["one"]), question(answers: ["two"]), question()])
        engine.check("one")
        engine.finishOnTimeout(); engine.finishOnTimeout()
        XCTAssertEqual(engine.answers.count, 3)
        XCTAssertEqual(engine.answers.first?.submittedAnswer, "one")
        XCTAssertEqual(engine.answers.last?.submittedAnswer, "")
        XCTAssertEqual(engine.correctCount, 1)
        XCTAssertTrue(engine.finished)
        XCTAssertFalse(engine.allCorrect)
    }
    func testEmptyQuizIsNeverPassed() {
        var engine = QuizEngine(questions: [])
        engine.finishOnTimeout()
        XCTAssertFalse(engine.allCorrect)
    }
    func testSpeechNumeralsMatchRecognizerOutput() {
        XCTAssertEqual(SpeechSimilarity.normalize("I have twenty-one books."), "i have 21 books")
        XCTAssertEqual(SpeechSimilarity.percent(expected: "I have twenty one books", actual: "I have 21 books!"), 100)
        XCTAssertEqual(SpeechSimilarity.percent(expected: "Hello", actual: ""), 0)
        XCTAssertLessThan(SpeechSimilarity.percent(expected: "I like learning English", actual: "Bananas are yellow"), 60)
        let aligned = SpeechSimilarity.alignment(expected: "I have a cat.", actual: "I have a dog")
        XCTAssertEqual(aligned.expected.map(\.matched), [true, true, true, false])
        XCTAssertEqual(aligned.spoken.map(\.matched), [true, true, true, false])
        XCTAssertEqual(aligned.expected.last?.text, "cat")
        let numerals = SpeechSimilarity.alignment(expected: "I have twenty-one books.", actual: "I have 21 books")
        XCTAssertTrue(numerals.expected.allSatisfy(\.matched))
        XCTAssertTrue(SpeechSimilarity.alignment(expected: "Hello there", actual: "").expected.allSatisfy { !$0.matched })
    }
    func testLeaderboardWindowCentersOnRankAndKeepsFriendsOrdered() {
        XCTAssertEqual(LeaderboardWindow.page(for: 1, size: 11), 0)
        XCTAssertEqual(LeaderboardWindow.page(for: 4000, size: 11), 363)
        XCTAssertTrue(LeaderboardWindow.covers(rank: 4000, playerRanks: Array(3994...4004)))
        XCTAssertFalse(LeaderboardWindow.covers(rank: 4000, playerRanks: [1, 2, 3]))
        XCTAssertEqual(LeaderboardWindow.aroundIDs(youID: "me", orderedIDs: ["a", "b", "me", "c", "d"], radius: 1), ["b", "me", "c"])
        XCTAssertTrue(LeaderboardWindow.aroundIDs(youID: "me", orderedIDs: ["a", "b"], radius: 2).isEmpty)
        let places = LeaderboardWindow.friendPlaces(youID: "me", youName: "Me", youPoints: 100, youAvatar: nil, friends: [
            FriendSeed(id: "a", username: "Ada", points: 150, avatarUrl: nil),
            FriendSeed(id: "me", username: "Old", points: 1, avatarUrl: nil),
            FriendSeed(id: "b", username: "Bea", points: 100, avatarUrl: nil)
        ])
        XCTAssertEqual(places.map(\.username), ["Ada", "Bea", "Me"])
        XCTAssertEqual(places.map(\.place), [1, 2, 3])
        XCTAssertEqual(places.last?.isYou, true)
    }
    func testStudyReminderUsesChosenClockOnTheNextSevenDays() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let slots = StudyReminderPlan.upcoming(hour: 26, minute: -5, count: 7, from: now, calendar: calendar)
        XCTAssertEqual(slots.count, 7)
        XCTAssertEqual(slots[0].hour, 23)
        XCTAssertEqual(slots[0].minute, 0)
        let tomorrow = calendar.dateComponents([.year, .month, .day], from: calendar.date(byAdding: .day, value: 1, to: now)!)
        XCTAssertEqual(slots[0].year, tomorrow.year)
        XCTAssertEqual(slots[0].month, tomorrow.month)
        XCTAssertEqual(slots[0].day, tomorrow.day)
        let week = calendar.dateComponents([.day], from: calendar.date(byAdding: .day, value: 7, to: now)!)
        XCTAssertEqual(slots[6].day, week.day)
        XCTAssertEqual(slots[6].hour, 23)
        let evening = StudyReminderPlan.upcoming(hour: 21, minute: 30, count: 1, from: now, calendar: calendar)
        XCTAssertEqual(evening[0].hour, 21)
        XCTAssertEqual(evening[0].minute, 30)
    }
    func testMotionRevealCountsTheScoreAndTurnsTheCard() {
        XCTAssertEqual(MotionReveal.counted(target: 7, progress: 0), 0)
        XCTAssertEqual(MotionReveal.counted(target: 7, progress: 0.5), 3)
        XCTAssertEqual(MotionReveal.counted(target: 7, progress: 1), 7)
        XCTAssertEqual(MotionReveal.counted(target: 7, progress: 3), 7)
        XCTAssertEqual(MotionReveal.counted(target: -4, progress: 0.5), -2)
        XCTAssertFalse(MotionReveal.showsBack(progress: 0.5))
        XCTAssertTrue(MotionReveal.showsBack(progress: 0.51))
        XCTAssertEqual(MotionReveal.stagger(index: 2), 0.24, accuracy: 0.0001)
        XCTAssertEqual(MotionReveal.stagger(index: -1), 0)
    }
    func testSTOMPHeaderEscapesAndUnicodeJSONRoundTrip() {
        let frame = STOMPFrame(command: "MESSAGE", headers: ["destination": "/user/queue/duel-found", "custom": "colon:line\nslash\\"], body: "{\"username\":\"Саша\"}")
        XCTAssertEqual(STOMPFrame.parse(frame.encoded)?.body, frame.body)
        XCTAssertEqual(STOMPFrame.parse(frame.encoded)?.headers["custom"], frame.headers["custom"])
        XCTAssertTrue(frame.encoded.hasSuffix("\0"))
    }
    func testSTOMPConnectDoesNotEscapeAuthorizationHeader() {
        let frame = STOMPFrame(command: "CONNECT", headers: ["Authorization": "Bearer token", "host": "host:443"])
        XCTAssertTrue(frame.encoded.contains("host:host:443"))
    }
    func testSTOMPParsesCRLFAndFirstDuplicateHeader() {
        let frame = STOMPFrame.parse("\nMESSAGE\r\ndestination:/queue/result\r\ndestination:/wrong\r\n\r\n{}\0")
        XCTAssertEqual(frame?.headers["destination"], "/queue/result")
        XCTAssertEqual(frame?.body, "{}")
        XCTAssertNil(STOMPFrame.parse("\n"))
    }
    func testWireContractPreservesIsCompletedKeyAndPagination() throws {
        let json = #"{"content":[{"id":"abc","topic":"Present Simple","difficulty":"EASY","isCompleted":true}],"currentPage":0,"totalPages":1,"totalItems":1}"#
        let page = try JSONDecoder().decode(Page<LessonSummary>.self, from: Data(json.utf8))
        XCTAssertTrue(page.content[0].isCompleted)
        XCTAssertEqual(page.totalItems, 1)
    }
    func testDuelFinishUsesMillisecondsAndServerFieldNames() throws {
        let request = DuelFinish(duelId: "duel", correctAnswers: 1, timeSpent: 12000, answers: [SubmittedAnswer(questionId: "q", submittedAnswer: "yes")])
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: Any])
        XCTAssertEqual(json["timeSpent"] as? Int, 12000)
        let answers = try XCTUnwrap(json["answers"] as? [[String: String]])
        XCTAssertEqual(answers[0]["questionId"], "q")
        XCTAssertEqual(answers[0]["submittedAnswer"], "yes")
    }
    func testDuelResultSupportsOldServerAndCorrelatedNewServer() throws {
        let old = #"{"player1Score":7,"player2Score":5,"winner":"alice","goldAwarded":12,"ratingDelta":10,"leagueId":"BRONZE","leaguePromoted":false,"experienceAwarded":30,"newLevel":2}"#
        let decoder = JSONDecoder()
        XCTAssertNil(try decoder.decode(DuelResult.self, from: Data(old.utf8)).duelId)
        let newer = old.dropLast() + #", "duelId":"current-duel"}"#
        XCTAssertEqual(try decoder.decode(DuelResult.self, from: Data(newer.utf8)).duelId, "current-duel")
    }
}
