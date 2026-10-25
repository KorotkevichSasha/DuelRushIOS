import Foundation

public struct Tokens: Codable, Equatable, Sendable {
    public let accessToken: String
    public let refreshToken: String
}

public struct Registration: Decodable {
    public let email: String
    public let verificationRequired: Bool
    public let emailSent: Bool
}

public struct MessageResponse: Decodable { public let message: String }

public struct AudioQuestion: Decodable, Identifiable {
    public let id: String
    public let type: String
    public let questionText: String
    public let audioUrl: String?
}

public struct DuelStats: Decodable {
    public let total: Int
    public let wins: Int
    public let losses: Int
    public let draws: Int
    public let winRate: Int
}

public struct Page<T: Decodable>: Decodable {
    public let content: [T]
    public let currentPage: Int
    public let totalPages: Int
    public let totalItems: Int
}

public struct League: Decodable {
    public let id: String
    public let name: String
    public let minimumPoints: Int
    public let nextLeaguePoints: Int?
    public let progressPercent: Int
    public let pointsToNextLeague: Int?
}

public struct Economy: Decodable {
    public let gold: Int
    public let rushCharges: Int
    public let maxRushCharges: Int
    public let nextRushChargeAt: String?
    public let minutesPerCharge: Int
    public let dailyGiftAvailable: Bool
    public let dailyTipAvailable: Bool
    public let rewardedAdAvailableAt: String?
    public let rewardedAdsRemainingToday: Int
    public let unlimitedEnergy: Bool
    public let unlimitedEnergyUntil: String?
    public let ratingPoints: Int
    public let league: League
    public let duelStreakDays: Int?
    public let streakRepairAvailable: Bool?
    public let level: Int?
    public let experience: Int?
    public let experienceIntoLevel: Int?
    public let experienceForNextLevel: Int?
    public let duelStreakFreezeUntil: String?
    public let rewardBoostDuelsRemaining: Int?
    public let chatReactionMask: Int?
}

public struct Profile: Decodable, Identifiable {
    public let id: String
    public let username: String
    public let email: String
    public let points: Int
    public let avatarUrl: String?
    public let lastLogin: String?
    public let economy: Economy?
    public let unlockedAvatarIndices: [Int]?
    public let customAvatarUnlocked: Bool?
}

public struct Question: Codable, Identifiable, Equatable {
    public let id: String
    public let difficulty: String
    public let type: String
    public let questionText: String
    public let options: [String]
    public let correctAnswers: [String]
    public let audioUrl: String?
}

public struct LessonSummary: Decodable, Identifiable {
    public let id: String
    public let topic: String
    public let difficulty: String
    public let isCompleted: Bool
}

public struct Lesson: Decodable {
    public let id: String
    public let topic: String
    public let difficulty: String
    public let questions: [Question]
}

public struct LearningReward: Decodable {
    public let goldAwarded: Int
    public let totalGold: Int
    public let firstCompletion: Bool
}

public struct DailyGift: Decodable {
    public let goldAwarded: Int
    public let rushChargesAwarded: Int
    public let awarded: Bool
    public let economy: Economy
}

public struct Word: Decodable, Identifiable {
    public var id: String { wordId }
    public let userId: String
    public let wordId: String
    public let term: String
    public let translation: String
    public let repetitions: Int
    public let easinessFactor: Double
    public let nextReviewDate: String
}

public struct Friend: Decodable, Identifiable {
    public let id: String
    public let username: String
    public let points: Int
    public let avatarUrl: String?
}

public struct Relationship: Decodable, Identifiable {
    public let id: String
    public let fromUserId: String
    public let fromUsername: String
    public let fromAvatarUrl: String?
    public let toUserId: String
    public let toUsername: String
    public let toAvatarUrl: String?
    public let status: String
}

public struct RankedUser: Decodable, Identifiable {
    public let id: String
    public let username: String
    public let points: Int
    public let avatarUrl: String?
    public let rank: Int
    public let pointsToNextRank: Int?
    public let league: League?
    public let level: Int?
}

public struct Leaderboard: Decodable {
    public let top: Page<RankedUser>
    public let currentUser: RankedUser
}

public struct Achievement: Decodable, Identifiable {
    public var id: String { achievementId }
    public let achievementId: String
    public let title: String
    public let description: String
    public let type: String
    public let level: String
    public let requiredValue: Int
    public let currentValue: Int
    public let isAchieved: Bool
    public let iconUrl: String?
    public let rewardGold: Int
    public let rewardClaimed: Bool
}

public struct AchievementReward: Decodable {
    public let claimedGold: Int
    public let totalGold: Int
    public let achievement: Achievement
}

public struct DuelPlayer: Codable {
    public let userId: String
    public let username: String
    public let points: Int
    public let avatarUrl: String?
    public var virtualPlayer: Bool? = nil
}

public struct Duel: Codable {
    public let id: String
    public let player1: DuelPlayer
    public let player2: DuelPlayer
    public let questions: [Question]
}

public struct DuelFound: Codable {
    public let duel: Duel
    public let opponentId: String
    public let difficulty: String
    public let durationMillis: Int
    public let friendChallenge: Bool
}

public struct DuelResult: Codable {
    public let duelId: String?
    public let player1Score: Int
    public let player2Score: Int
    public let winner: String?
    public let forfeitedBy: String?
    public let goldAwarded: Int
    public let ratingDelta: Int
    public let leagueId: String
    public let leaguePromoted: Bool
    public let experienceAwarded: Int
    public let newLevel: Int
    public let previousLeagueId: String?
    public let leagueBonusGold: Int?
    public let duelStreakDays: Int?
    public let previousLevel: Int?
    public let levelPromoted: Bool?
    public let levelBonusGold: Int?
    public let previousMaxRushCharges: Int?
    public let newMaxRushCharges: Int?
    public let rewardMultiplierApplied: Bool?
}

public struct DuelReview: Decodable, Identifiable {
    public var id: Int { questionNumber }
    public let questionNumber: Int
    public let questionText: String
    public let type: String
    public let submittedAnswer: String?
    public let correctAnswer: String?
    public let correct: Bool
}

public struct DuelHistory: Decodable, Identifiable {
    public let id: String
    public let player1: DuelPlayer
    public let player1Score: Int
    public let player1Time: Int
    public let player2: DuelPlayer
    public let player2Score: Int
    public let player2Time: Int
    public let mode: String?
    public let yourAnswers: [DuelReview]?
    public let opponentAnswers: [DuelReview]?
}

public struct Challenge: Codable, Identifiable {
    public var id: String { challengeId }
    public let challengeId: String
    public let challengerId: String
    public let challengerUsername: String
    public let difficulty: String
    public let expiresAt: String
}

public struct SubmittedAnswer: Codable, Equatable {
    public let questionId: String
    public let submittedAnswer: String
    public init(questionId: String, submittedAnswer: String) {
        self.questionId = questionId
        self.submittedAnswer = submittedAnswer
    }
}

public struct DuelFinish: Encodable {
    public let duelId: String
    public let correctAnswers: Int
    public let timeSpent: Int
    public let answers: [SubmittedAnswer]
}
