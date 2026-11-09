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

public enum StudyReminderPlan {
    public static func clamped(hour: Int, minute: Int) -> (hour: Int, minute: Int) {
        (min(23, max(0, hour)), min(59, max(0, minute)))
    }

    /// The next local days after `now`, at the chosen clock. Today is omitted: opening the app already counts as practice.
    public static func upcoming(hour: Int, minute: Int, count: Int = 7, from now: Date = Date(), calendar: Calendar = .current) -> [DateComponents] {
        let clock = clamped(hour: hour, minute: minute)
        return (1...max(0, count)).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: now) else { return nil }
            var parts = calendar.dateComponents([.year, .month, .day], from: date)
            parts.hour = clock.hour
            parts.minute = clock.minute
            return parts
        }
    }
}

public enum MotionReveal {
    /// Whole score while a 0...1 reveal is running. Values outside that range stay on the ends.
    public static func counted(target: Int, progress: Double) -> Int {
        let span = min(1, max(0, progress))
        return Int((Double(target) * span).rounded(.towardZero))
    }

    /// A card shows its back once the turn has passed the edge-on point.
    public static func showsBack(progress: Double) -> Bool {
        progress > 0.5
    }

    public static func stagger(index: Int, step: Double = 0.12) -> Double {
        Double(max(0, index)) * step
    }
}
