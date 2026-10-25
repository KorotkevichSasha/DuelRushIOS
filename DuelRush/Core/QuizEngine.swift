import Foundation

public struct QuizEngine: Codable {
    public let questions: [Question]
    public private(set) var index = 0
    public private(set) var answers: [SubmittedAnswer] = []
    public private(set) var checked = false
    public private(set) var correctCount = 0
    public private(set) var finished = false

    public init(questions: [Question]) { self.questions = questions }
    public var current: Question? { questions.indices.contains(index) ? questions[index] : nil }
    public var allCorrect: Bool { finished && !questions.isEmpty && correctCount == questions.count }
    public var lastCorrect: Bool {
        guard let current, let last = answers.last else { return false }
        return AnswerEvaluator.matches(current, answer: last.submittedAnswer)
    }

    public mutating func check(_ answer: String) {
        guard !finished, !checked, let current else { return }
        answers.append(SubmittedAnswer(questionId: current.id, submittedAnswer: answer))
        if AnswerEvaluator.matches(current, answer: answer) { correctCount += 1 }
        checked = true
    }

    public mutating func advance() {
        guard checked, !finished else { return }
        if index + 1 == questions.count { finished = true }
        else { index += 1; checked = false }
    }

    public mutating func finishOnTimeout() {
        guard !finished else { return }
        let answered = answers.count
        if answered < questions.count {
            answers += questions.dropFirst(answered).map { SubmittedAnswer(questionId: $0.id, submittedAnswer: "") }
        }
        finished = true
    }
}
