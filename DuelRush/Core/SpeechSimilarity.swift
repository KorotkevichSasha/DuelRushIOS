import Foundation

public enum SpeechSimilarity {
    private static let numbers: [String: Int] = [
        "zero": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5,
        "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11,
        "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16,
        "seventeen": 17, "eighteen": 18, "nineteen": 19, "twenty": 20, "thirty": 30,
        "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90
    ]
    public static func normalize(_ text: String) -> String {
        let words = text.lowercased().replacingOccurrences(of: "[^a-z0-9']+", with: " ", options: .regularExpression)
            .split(separator: " ").map(String.init)
        var result: [String] = [], index = 0
        while index < words.count {
            if var value = numbers[words[index]] {
                if value >= 20 && value <= 90 && value % 10 == 0 && index + 1 < words.count,
                   let unit = numbers[words[index + 1]], (1...9).contains(unit) {
                    value += unit; index += 1
                }
                result.append(String(value))
            } else { result.append(words[index]) }
            index += 1
        }
        return result.joined(separator: " ")
    }
    public struct SpeechWord: Equatable, Identifiable {
        public let id: Int
        public let text: String
        public let matched: Bool
        public init(id: Int, text: String, matched: Bool) {
            self.id = id
            self.text = text
            self.matched = matched
        }
    }

    /// Words that line up stay marked as heard. A miss is a word the listener skipped, changed, or added.
    public static func alignment(expected: String, actual: String) -> (expected: [SpeechWord], spoken: [SpeechWord]) {
        let left = tokens(expected)
        let right = tokens(actual)
        let matched = lcsMask(left.normalized, right.normalized)
        return (words(left.display, mask: matched.left), words(right.display, mask: matched.right))
    }

    public static func percent(expected: String, actual: String) -> Int {
        let lhs = normalize(expected), rhs = normalize(actual)
        guard !lhs.isEmpty, !rhs.isEmpty else { return 0 }
        if lhs == rhs { return 100 }
        let left = Set(lhs.split(separator: " ")), right = Set(rhs.split(separator: " "))
        let wordScore = Double(left.intersection(right).count) / Double(left.union(right).count)
        let a = Array(lhs), b = Array(rhs)
        var previous = Array(0...b.count)
        for (i, char) in a.enumerated() {
            var current = [i + 1] + Array(repeating: 0, count: b.count)
            for (j, other) in b.enumerated() {
                current[j + 1] = min(current[j] + 1, previous[j + 1] + 1, previous[j] + (char == other ? 0 : 1))
            }
            previous = current
        }
        let editScore = 1 - Double(previous[b.count]) / Double(max(a.count, b.count))
        return Int(min(1, max(0, wordScore * 0.45 + editScore * 0.55)) * 100)
    }

    private static func tokens(_ text: String) -> (display: [String], normalized: [String]) {
        let display = text.split(whereSeparator: \.isWhitespace).map { token in
            String(token).trimmingCharacters(in: CharacterSet.punctuationCharacters.subtracting(CharacterSet(charactersIn: "'’‘ʼ")))
        }.filter { !$0.isEmpty }
        let normalized = normalize(text).split(separator: " ").map(String.init)
        guard display.count == normalized.count else { return (normalized, normalized) }
        return (display, normalized)
    }

    private static func words(_ display: [String], mask: [Bool]) -> [SpeechWord] {
        display.enumerated().map { SpeechWord(id: $0.offset, text: $0.element, matched: mask[$0.offset]) }
    }

    private static func lcsMask(_ left: [String], _ right: [String]) -> (left: [Bool], right: [Bool]) {
        let rows = left.count, columns = right.count
        guard rows > 0, columns > 0 else {
            return (Array(repeating: false, count: rows), Array(repeating: false, count: columns))
        }
        var scores = Array(repeating: Array(repeating: 0, count: columns + 1), count: rows + 1)
        for row in 1...rows {
            for column in 1...columns {
                if left[row - 1] == right[column - 1] { scores[row][column] = scores[row - 1][column - 1] + 1 }
                else { scores[row][column] = max(scores[row - 1][column], scores[row][column - 1]) }
            }
        }
        var leftMask = Array(repeating: false, count: rows)
        var rightMask = Array(repeating: false, count: columns)
        var row = rows, column = columns
        while row > 0, column > 0 {
            if left[row - 1] == right[column - 1] {
                leftMask[row - 1] = true
                rightMask[column - 1] = true
                row -= 1
                column -= 1
            } else if scores[row - 1][column] >= scores[row][column - 1] { row -= 1 }
            else { column -= 1 }
        }
        return (leftMask, rightMask)
    }
}
