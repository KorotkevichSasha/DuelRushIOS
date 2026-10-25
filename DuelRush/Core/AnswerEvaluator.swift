import Foundation

public enum AnswerEvaluator {
    public static func normalize(_ input: String) -> String {
        EnglishContractions.expand(input)
            .replacingOccurrences(of: "[^\\p{L}\\p{N}']+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }

    public static func matches(_ question: Question, answer: String) -> Bool {
        let actual = normalize(answer)
        return question.correctAnswers.contains { expected in
            let expected = normalize(expected)
            return expected == actual || (question.type == "SENTENCE_CONSTRUCTION" && movableAdverbs(expected, actual))
        }
    }

    private static func movableAdverbs(_ expected: String, _ actual: String) -> Bool {
        let lhs = expected.split(separator: " ").map(String.init)
        let rhs = actual.split(separator: " ").map(String.init)
        let movable: (String) -> Bool = { $0.hasSuffix("ly") && $0.count > 3 && !["only", "early", "likely"].contains($0) }
        let adverbs = lhs.filter(movable).sorted()
        return !adverbs.isEmpty && lhs.count == rhs.count && adverbs == rhs.filter(movable).sorted()
            && lhs.filter { !movable($0) } == rhs.filter { !movable($0) }
    }
}
