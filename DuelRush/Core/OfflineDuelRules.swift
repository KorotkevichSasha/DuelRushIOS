import Foundation

public struct OfflineOpponent: Codable, Equatable {
    public let name: String
    public let score: Int
    public let timeSpent: Int
}

public enum OfflineDuelRules {
    public static func durationMillis(difficulty: String) -> Int {
        switch difficulty { case "EASY": return 180_000; case "HARD": return 75_000; default: return 120_000 }
    }
    public static func opponent(name: String, difficulty: String, rolls: [Double], timeRoll: Double) -> OfflineOpponent {
        let accuracy: Double
        switch difficulty { case "EASY": accuracy = 0.48; case "HARD": accuracy = 0.82; default: accuracy = 0.68 }
        let score = rolls.filter { $0 >= 0 && $0 < accuracy }.count
        let duration = durationMillis(difficulty: difficulty)
        return OfflineOpponent(name: name, score: score, timeSpent: Int(Double(duration) * (0.45 + min(1, max(0, timeRoll)) * 0.45)))
    }
    public static func outcome(yourScore: Int, yourTime: Int, opponent: OfflineOpponent) -> String {
        if yourScore != opponent.score { return yourScore > opponent.score ? L10n.text("Победа!") : L10n.text("Победил бот") }
        if yourTime != opponent.timeSpent { return yourTime < opponent.timeSpent ? L10n.text("Победа!") : L10n.text("Победил бот") }
        return L10n.text("Ничья")
    }
}
