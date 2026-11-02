import Foundation

enum AppLanguage: String, CaseIterable {
    case system, ru, en, tr, es, pt
    var title: String {
        switch self {
        case .system: return L10n.text("Как на устройстве")
        case .ru: return "Русский"
        case .en: return "English"
        case .tr: return "Türkçe"
        case .es: return "Español"
        case .pt: return "Português"
        }
    }
    static func resolved(_ selection: String, preferred: [String] = Locale.preferredLanguages) -> String {
        if selection != "system", let language = AppLanguage(rawValue: selection) { return language.rawValue }
        for identifier in preferred {
            let code = identifier.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? ""
            if let language = AppLanguage(rawValue: code), language != .system { return code }
        }
        return "en"
    }
}

/// Keep interpolation arguments outside the translation key, including user names and answers.
struct LocalizationMessage: ExpressibleByStringLiteral, ExpressibleByStringInterpolation {
    let key: String
    let arguments: [String]
    init(stringLiteral value: String) { key = value; arguments = [] }
    init(stringInterpolation value: StringInterpolation) { key = value.key; arguments = value.arguments }
    struct StringInterpolation: StringInterpolationProtocol {
        var key = ""
        var arguments: [String] = []
        init(literalCapacity: Int, interpolationCount: Int) { }
        mutating func appendLiteral(_ literal: String) { key += literal }
        mutating func appendInterpolation<T>(_ value: T) {
            key += "{\(arguments.count)}"; arguments.append(String(describing: value))
        }
    }
}

enum L10n {
    static var language: String {
        AppLanguage.resolved(UserDefaults.standard.string(forKey: "duelrush.language") ?? "system")
    }
    private static let dictionaries: [String: [String: String]] = {
        guard let url = Bundle.main.url(forResource: "Localization", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let value = try? JSONDecoder().decode([String: [String: String]].self, from: data) else { return [:] }
        return value
    }()
    static func text(_ message: LocalizationMessage) -> String {
        render(dictionaries[language]?[message.key] ?? message.key, arguments: message.arguments)
    }
    static func render(_ template: String, arguments: [String]) -> String {
        guard let regex = try? NSRegularExpression(pattern: "\\{([0-9]+)\\}") else { return template }
        var result = template
        // Reverse substitution avoids interpreting braces inside names or user content as placeholders.
        for match in regex.matches(in: template, range: NSRange(template.startIndex..., in: template)).reversed() {
            guard let numberRange = Range(match.range(at: 1), in: template),
                  let number = Int(template[numberRange]), arguments.indices.contains(number),
                  let range = Range(match.range, in: result) else { continue }
            result.replaceSubrange(range, with: arguments[number])
        }
        return result
    }
    static func content(_ original: String, exercise: Bool = false) -> String {
        // Translating a Russian translation exercise into its English answer would reveal it.
        if exercise && language == "en" { return original }
        return dictionaries[language]?[original] ?? original
    }
}
