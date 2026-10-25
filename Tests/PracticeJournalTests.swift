import XCTest
@testable import DuelRushCore

final class PracticeJournalTests: XCTestCase {
    private func engine() -> QuizEngine {
        QuizEngine(questions: [Question(id: "q1", difficulty: "EASY", type: "FILL_IN_INPUT", questionText: "Say hello", options: [], correctAnswers: ["Hello"], audioUrl: nil)])
    }

    @MainActor
    func testJournalRoundTripRestoresCheckedAnswerWithoutCountingTwice() async throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: base) }
        let journal = PracticeJournal(baseDirectory: base)
        let owner = UUID().uuidString
        var quiz = engine(); quiz.check("hello")
        let id = UUID()
        let snapshot = WorkoutSnapshot(id: id, version: 1, title: "Test", mode: .lesson("lesson"), started: Date(), deadline: nil, engine: quiz, submitted: false, finishedAt: nil, offlineOpponent: nil)
        try journal.save(snapshot, owner: owner)
        var restored = try XCTUnwrap(journal.active(owner: owner)).engine
        XCTAssertEqual(try journal.active(owner: owner)?.id, id)
        XCTAssertEqual(restored.answers.count, 1)
        restored.check("hello"); restored.advance()
        XCTAssertEqual(restored.correctCount, 1)
        XCTAssertTrue(restored.allCorrect)
    }

    @MainActor
    func testOldSnapshotWithoutDuelMetadataStillRestores() async throws {
        let snapshot = WorkoutSnapshot(id: UUID(), version: 1, title: "Old practice", mode: .practice,
            started: Date(), deadline: nil, engine: engine(), submitted: false, finishedAt: nil, offlineOpponent: nil)
        let data = try JSONEncoder().encode(snapshot)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json.removeValue(forKey: "duelContext"); json.removeValue(forKey: "preparationUntil"); json.removeValue(forKey: "settledResult")
        let restored = try JSONDecoder().decode(WorkoutSnapshot.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(restored.duelContext)
        XCTAssertNil(restored.preparationUntil)
        XCTAssertEqual(restored.engine.questions.count, 1)
    }

    @MainActor
    func testDifferentAccountsAndGuestHaveSeparateHistoryAndDeletion() async throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: base) }
        let journal = PracticeJournal(baseDirectory: base)
        let first = UUID().uuidString, second = UUID().uuidString
        let result = LocalPracticeResult(id: UUID(), date: Date(), title: "Guest", correctCount: 1, questionCount: 1, timeSpent: 1000, opponent: nil, questions: engine().questions, answers: [])
        try journal.append(result, owner: first)
        XCTAssertTrue(try journal.results(owner: second).isEmpty)
        XCTAssertTrue(try journal.results(owner: "guest").isEmpty)
        try journal.append(result, owner: second)
        try journal.deleteAll(owner: first)
        XCTAssertTrue(try journal.results(owner: first).isEmpty)
        XCTAssertEqual(try journal.results(owner: second).count, 1)
    }

    @MainActor
    func testRetryDoesNotDuplicateLocalResultAndHistoryIsBounded() async throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: base) }
        let journal = PracticeJournal(baseDirectory: base)
        let owner = UUID().uuidString
        let result = LocalPracticeResult(id: UUID(), date: Date(), title: "Test", correctCount: 0, questionCount: 1, timeSpent: 5000, opponent: nil, questions: engine().questions, answers: [])
        try journal.append(result, owner: owner); try journal.append(result, owner: owner)
        XCTAssertEqual(try journal.results(owner: owner).count, 1)
        for _ in 0..<105 {
            try journal.append(LocalPracticeResult(id: UUID(), date: Date(), title: "Test", correctCount: 0, questionCount: 1, timeSpent: 0, opponent: nil, questions: [], answers: []), owner: owner)
        }
        XCTAssertEqual(try journal.results(owner: owner).count, 100)
    }

    func testOfflineDifficultyChangesAccuracyAndDuration() {
        let rolls = [0.1, 0.5, 0.7, 0.9]
        let easy = OfflineDuelRules.opponent(name: "Bot", difficulty: "EASY", rolls: rolls, timeRoll: 0)
        let hard = OfflineDuelRules.opponent(name: "Bot", difficulty: "HARD", rolls: rolls, timeRoll: 1)
        XCTAssertEqual(easy.score, 1)
        XCTAssertEqual(hard.score, 3)
        XCTAssertEqual(OfflineDuelRules.durationMillis(difficulty: "HARD"), 75_000)
        XCTAssertEqual(OfflineDuelRules.outcome(yourScore: 1, yourTime: easy.timeSpent - 1, opponent: easy), "Победа!")
        XCTAssertEqual(OfflineDuelRules.outcome(yourScore: 1, yourTime: easy.timeSpent, opponent: easy), "Ничья")
    }
}
