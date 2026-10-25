import XCTest
@testable import DuelRushCore

final class LearningProgressTests: XCTestCase {
    private func result(_ date: Date, seconds: Int) -> LocalPracticeResult {
        LocalPracticeResult(id: UUID(), date: date, title: "Practice", correctCount: 1, questionCount: 1,
            timeSpent: seconds * 1000, opponent: nil, questions: [], answers: [])
    }
    func testHabitUsesLocalDaysAndCombinesShortSessions() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 3 * 3600)!
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        let older = calendar.date(byAdding: .day, value: -2, to: today)!
        let values = [result(today.addingTimeInterval(1), seconds: 30), result(today.addingTimeInterval(60), seconds: 90),
                      result(yesterday.addingTimeInterval(60), seconds: 120), result(older, seconds: 10)]
        let progress = LearningProgress(results: values, now: now, calendar: calendar)
        XCTAssertEqual(progress.minutesToday, 2)
        XCTAssertEqual(progress.streakDays, 3)
        let missingToday = LearningProgress(results: Array(values.dropFirst(2)), now: now, calendar: calendar)
        XCTAssertEqual(missingToday.minutesToday, 0)
        XCTAssertEqual(missingToday.streakDays, 2)
        let broken = LearningProgress(results: [result(older, seconds: 10)], now: now, calendar: calendar)
        XCTAssertEqual(broken.streakDays, 0)
    }
}
