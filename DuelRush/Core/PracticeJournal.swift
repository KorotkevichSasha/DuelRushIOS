import Foundation

struct WorkoutSnapshot: Codable {
    let id: UUID
    let version: Int
    let title: String
    let mode: WorkoutMode
    let started: Date
    let deadline: Date?
    let engine: QuizEngine
    let submitted: Bool
    let finishedAt: Date?
    let offlineOpponent: OfflineOpponent?
    var duelContext: DuelFound? = nil
    var preparationUntil: Date? = nil
    var settledResult: DuelResult? = nil
}

struct LocalPracticeResult: Codable, Identifiable {
    let id: UUID
    let date: Date
    let title: String
    let correctCount: Int
    let questionCount: Int
    let timeSpent: Int
    let opponent: OfflineOpponent?
    let questions: [Question]
    let answers: [SubmittedAnswer]
}

@MainActor
struct PracticeJournal {
    let baseDirectory: URL?
    init(baseDirectory: URL? = nil) { self.baseDirectory = baseDirectory }
    private var writeOptions: Data.WritingOptions {
        #if os(iOS)
        return [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        #else
        return [.atomic]
        #endif
    }
    private func directory(owner: String) throws -> URL {
        let base = try baseDirectory ?? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let safeOwner = UUID(uuidString: owner)?.uuidString ?? "guest"
        let directory = base.appendingPathComponent("DuelRushPractice/\(safeOwner)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
    func save(_ snapshot: WorkoutSnapshot, owner: String) throws {
        let data = try JSONEncoder().encode(snapshot)
        try data.write(to: directory(owner: owner).appendingPathComponent("active.json"), options: writeOptions)
    }
    func active(owner: String) throws -> WorkoutSnapshot? {
        let file = try directory(owner: owner).appendingPathComponent("active.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        let snapshot = try JSONDecoder().decode(WorkoutSnapshot.self, from: Data(contentsOf: file))
        guard snapshot.version == 1, !snapshot.engine.questions.isEmpty,
              snapshot.engine.questions.indices.contains(snapshot.engine.index),
              snapshot.engine.answers.count <= snapshot.engine.questions.count else { return nil }
        for (question, answer) in zip(snapshot.engine.questions, snapshot.engine.answers) {
            guard question.id == answer.questionId else { return nil }
        }
        return snapshot
    }
    func clearActive(owner: String) throws {
        let file = try directory(owner: owner).appendingPathComponent("active.json")
        if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
    }
    func results(owner: String) throws -> [LocalPracticeResult] {
        let file = try directory(owner: owner).appendingPathComponent("history.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try JSONDecoder().decode([LocalPracticeResult].self, from: Data(contentsOf: file))
    }
    func append(_ result: LocalPracticeResult, owner: String) throws {
        var history = try results(owner: owner)
        guard !history.contains(where: { $0.id == result.id }) else { return }
        history.insert(result, at: 0)
        let data = try JSONEncoder().encode(Array(history.prefix(100)))
        try data.write(to: directory(owner: owner).appendingPathComponent("history.json"), options: writeOptions)
    }
    func deleteAll(owner: String) throws {
        // This path is constructed from an app-specific directory and a UUID, never an arbitrary user path.
        let directory = try directory(owner: owner)
        try FileManager.default.removeItem(at: directory)
    }
}
