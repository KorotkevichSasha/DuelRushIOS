import Foundation

struct DuelChatMessage: Codable, Identifiable, Equatable {
    let id: Int64
    let senderId: String
    let text: String
    let reaction: Bool
    let createdAt: String
}

struct DuelChatRequest: Encodable {
    let text: String
    let reaction: Bool
}

struct OpponentProgress: Decodable {
    let answeredQuestions: Int
    let totalQuestions: Int
    let finished: Bool
}

struct DuelRewardBoost: Decodable {
    let goldAwarded: Int
    let experienceAwarded: Int
    let totalGold: Int
    let totalExperience: Int
    let previousLevel: Int
    let newLevel: Int
    let previousMaxRushCharges: Int
    let newMaxRushCharges: Int
    let levelBonusGold: Int
}

enum DuelPreparation {
    static func seconds(for found: DuelFound) -> TimeInterval {
        3
    }
    static func remaining(until date: Date?, now: Date = Date()) -> Int {
        guard let date else { return 0 }
        return max(0, Int(ceil(date.timeIntervalSince(now))))
    }
    static func elapsed(since start: Date, now: Date, maximum: Int = 180_000) -> Int {
        max(0, min(maximum, Int(now.timeIntervalSince(start) * 1000)))
    }
}

struct MatchmakingEstimate: Decodable {
    let difficulty: String
    let averageWaitSeconds: Int
    let waitingPlayers: Int
    let botFallbackSeconds: Int
}

enum MatchmakingTiming {
    static func fallbackSeconds(_ value: Int?) -> Int {
        guard let value, (5...120).contains(value) else { return 25 }
        return value
    }
    // Leave two seconds before the queue's server timeout, which otherwise sends a failure.
    static func fallbackDelay(_ value: Int?) -> TimeInterval {
        TimeInterval(fallbackSeconds(value) - 2)
    }
}

enum ChatRules {
    static let freeReactions = ["👋", "👍", "👏", "😂", "🤝"]
    static let premiumReactions = ["🤡", "💀", "🗿", "😂"]
    static let reactionPrice = 150
    static func unlocked(_ index: Int, mask: Int) -> Bool {
        premiumReactions.indices.contains(index) && (mask & (1 << index)) != 0
    }
    static func unread(_ messages: [DuelChatMessage], ownID: String, lastReadID: Int64) -> Int {
        messages.filter { $0.senderId != ownID && $0.id > lastReadID }.count
    }
    static func clean(_ text: String) -> String {
        let normalized = text.precomposedStringWithCompatibilityMapping
            .replacingOccurrences(of: "[\\p{Cf}]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "[\\p{Cc}\\s]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = "(?i)\\b(?:fuck\\p{L}*|motherfuck\\p{L}*|shit\\p{L}*|bullshit|bitch\\p{L}*|cunt\\p{L}*|asshole\\p{L}*|бля\\p{L}*|[хx][уy][йиеяю]\\p{L}*|(?:на|по|за|ни)[хx][уy]\\p{L}*|[еёe]б\\p{L}*|(?:за|вы|на|от|по|про|под|пере)[еёe]б\\p{L}*|п[ие]зд\\p{L}*|сука|суки|siktir\\p{L}*|orospu\\p{L}*|mierda|cabron|cabrón|caralho|porra)\\b"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return normalized }
        var result = normalized
        for match in regex.matches(in: normalized, range: NSRange(normalized.startIndex..., in: normalized)).reversed() {
            guard let range = Range(match.range, in: result) else { continue }
            result.replaceSubrange(range, with: String(repeating: "*", count: result[range].unicodeScalars.count))
        }
        return result
    }
    static func valid(_ text: String) -> Bool {
        let value = clean(text)
        return !value.isEmpty && value.utf16.count <= 280
    }
    static func limit(_ text: String, maximumUnits: Int = 280) -> String {
        var units = 0
        return String(text.prefix { character in
            let count = String(character).utf16.count
            guard units + count <= maximumUnits else { return false }
            units += count
            return true
        })
    }
}
