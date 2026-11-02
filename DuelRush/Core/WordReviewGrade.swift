import Foundation

enum WordReviewGrade: Int, CaseIterable {
    case forgot = 1, hard = 3, remembered = 5
    var title: String {
        switch self {
        case .forgot: return L10n.text("Забыл")
        case .hard: return L10n.text("С трудом")
        case .remembered: return L10n.text("Помню")
        }
    }
}
