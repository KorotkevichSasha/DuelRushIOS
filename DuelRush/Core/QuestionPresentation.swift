import Foundation

enum EnglishContractions {
    private static let forms = [
        "don't": "do not", "doesn't": "does not", "didn't": "did not", "isn't": "is not",
        "aren't": "are not", "wasn't": "was not", "weren't": "were not", "haven't": "have not",
        "hasn't": "has not", "hadn't": "had not", "won't": "will not", "wouldn't": "would not",
        "can't": "cannot", "couldn't": "could not", "shouldn't": "should not", "mustn't": "must not",
        "needn't": "need not", "shan't": "shall not", "mightn't": "might not", "i'm": "i am",
        "you're": "you are", "we're": "we are", "they're": "they are", "i've": "i have",
        "you've": "you have", "we've": "we have", "they've": "they have", "i'll": "i will",
        "you'll": "you will", "he'll": "he will", "she'll": "she will", "it'll": "it will",
        "we'll": "we will", "they'll": "they will"
    ]
    static func expand(_ value: String) -> String {
        let normalized = value.lowercased().replacingOccurrences(of: "[’‘ʼ]", with: "'", options: .regularExpression)
        guard let regex = try? NSRegularExpression(pattern: "[a-z]+(?:'[a-z]+)+") else { return normalized }
        var result = normalized
        for match in regex.matches(in: normalized, range: NSRange(normalized.startIndex..., in: normalized)).reversed() {
            guard let range = Range(match.range, in: result), let replacement = forms[String(result[range])] else { continue }
            result.replaceSubrange(range, with: replacement)
        }
        return result.replacingOccurrences(of: "\\bcan\\s+not\\b", with: "cannot", options: .regularExpression)
    }
}

enum QuestionPresentation {
    static func options(_ question: Question) -> [String] {
        guard question.type == "FILL_IN_CHOICE", question.options.count == 3 else { return question.options }
        let used = Set((question.options + question.correctAnswers).map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        guard let distractor = ["at", "by", "was", "never", "another", "having"].first(where: { !used.contains($0) }) else { return question.options }
        return question.options + [distractor]
    }
    static func prompt(_ question: Question) -> (text: String, hint: String?) {
        let raw = question.questionText
        guard let range = raw.range(of: "\\s*\\(подсказка:\\s*(.+)\\)\\s*$", options: [.regularExpression, .caseInsensitive]) else {
            return (L10n.content(raw.trimmingCharacters(in: .whitespacesAndNewlines), exercise: true), nil)
        }
        let suffix = String(raw[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        let hint = suffix.replacingOccurrences(of: "^\\(подсказка:\\s*|\\)\\s*$", with: "", options: [.regularExpression, .caseInsensitive])
        let translatedHint = L10n.content(hint, exercise: true)
        let normalized = " " + AnswerEvaluator.normalize(translatedHint) + " "
        let reveals = question.correctAnswers.contains {
            let answer = AnswerEvaluator.normalize($0)
            return !answer.isEmpty && normalized.contains(" " + answer + " ")
        }
        return (L10n.content(String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines), exercise: true), reveals || hint.isEmpty ? nil : translatedHint)
    }
}
