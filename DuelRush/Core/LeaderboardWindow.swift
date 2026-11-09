import Foundation

public struct FriendSeed: Equatable {
    public let id: String
    public let username: String
    public let points: Int
    public let avatarUrl: String?
    public init(id: String, username: String, points: Int, avatarUrl: String?) {
        self.id = id
        self.username = username
        self.points = points
        self.avatarUrl = avatarUrl
    }
}

public struct FriendPlace: Equatable, Identifiable {
    public let id: String
    public let username: String
    public let points: Int
    public let avatarUrl: String?
    public let place: Int
    public let isYou: Bool
    public init(id: String, username: String, points: Int, avatarUrl: String?, place: Int, isYou: Bool) {
        self.id = id
        self.username = username
        self.points = points
        self.avatarUrl = avatarUrl
        self.place = place
        self.isYou = isYou
    }
}

public enum LeaderboardWindow {
    /// Page index for a window centered on a 1-based rank. Matches the 0-based pages used by duel history.
    public static func page(for rank: Int, size: Int) -> Int {
        let safeSize = max(1, size)
        let start = max(1, max(1, rank) - safeSize / 2)
        return (start - 1) / safeSize
    }

    public static func covers(rank: Int, playerRanks: [Int]) -> Bool {
        guard let low = playerRanks.min(), let high = playerRanks.max() else { return false }
        return (low...high).contains(max(1, rank))
    }

    /// IDs already ordered by rank. Empty when the player is not in this page, so the caller can request another one.
    public static func aroundIDs(youID: String, orderedIDs: [String], radius: Int) -> [String] {
        guard let index = orderedIDs.firstIndex(of: youID) else { return [] }
        let span = max(0, radius)
        let start = max(0, index - span)
        let end = min(orderedIDs.count, index + span + 1)
        return Array(orderedIDs[start..<end])
    }

    public static func friendPlaces(youID: String, youName: String, youPoints: Int, youAvatar: String?, friends: [FriendSeed]) -> [FriendPlace] {
        var people = friends.filter { $0.id != youID }
        people.append(FriendSeed(id: youID, username: youName, points: youPoints, avatarUrl: youAvatar))
        let sorted = people.sorted { lhs, rhs in
            if lhs.points != rhs.points { return lhs.points > rhs.points }
            let order = lhs.username.localizedStandardCompare(rhs.username)
            if order != .orderedSame { return order == .orderedAscending }
            return lhs.id < rhs.id
        }
        return sorted.enumerated().map { index, player in
            FriendPlace(id: player.id, username: player.username, points: player.points, avatarUrl: player.avatarUrl, place: index + 1, isYou: player.id == youID)
        }
    }
}
