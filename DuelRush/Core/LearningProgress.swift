import Foundation

struct LearningProgress {
    let minutesToday: Int
    let streakDays: Int
    init(results: [LocalPracticeResult], now: Date = Date(), calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        minutesToday = results.filter { calendar.isDate($0.date, inSameDayAs: now) }
            .reduce(0) { $0 + max(0, $1.timeSpent) } / 60_000
        let days = Set(results.map { calendar.startOfDay(for: $0.date) })
        var cursor = today
        if !days.contains(cursor) { cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? cursor }
        var count = 0
        while days.contains(cursor) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor), previous < cursor else { break }
            cursor = previous
        }
        streakDays = count
    }
}

struct LeagueMilestone: Identifiable {
    let id: String
    let name: String
    let points: Int
    let bonusGold: Int
    static let all: [LeagueMilestone] = [
        .init(id: "EMBER", name: "Ember", points: 0, bonusGold: 0),
        .init(id: "COPPER", name: "Copper", points: 200, bonusGold: 30),
        .init(id: "SILVER", name: "Silver", points: 450, bonusGold: 50),
        .init(id: "GOLD", name: "Gold", points: 750, bonusGold: 75),
        .init(id: "SAPPHIRE", name: "Sapphire", points: 1100, bonusGold: 110),
        .init(id: "EMERALD", name: "Emerald", points: 1500, bonusGold: 150),
        .init(id: "RUBY", name: "Ruby", points: 1950, bonusGold: 200),
        .init(id: "OBSIDIAN", name: "Obsidian", points: 2450, bonusGold: 260),
        .init(id: "DIAMOND", name: "Diamond", points: 3000, bonusGold: 340),
        .init(id: "LEGEND", name: "Legend", points: 3650, bonusGold: 500)
    ]
}
