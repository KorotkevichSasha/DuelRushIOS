import Foundation

enum WorkoutMode: Codable {
    case lesson(String), practice, offline, duel(String)
    var isDuel: Bool { if case .duel = self { return true }; return false }
    var isCompetitive: Bool {
        switch self { case .duel, .offline: return true; default: return false }
    }
}
