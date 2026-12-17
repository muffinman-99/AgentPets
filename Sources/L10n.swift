import Foundation

/// 16 languages. Strings live in windows/lang/<code>.json (copied into Resources/lang by build.sh),
/// keyed by id; English is the fallback. The language follows the system unless chosen in the menu.
enum Lang {
    static let names: [(code: String, name: String)] = [
        ("en", "English"), ("zh-Hans", "简体中文"), ("zh-Hant", "繁體中文"), ("ja", "日本語"), ("ko", "한국어"),
        ("es", "Español"), ("fr", "Français"), ("de", "Deutsch"), ("pt-BR", "Português (Brasil)"), ("it", "Italiano"),
        ("ru", "Русский"), ("id", "Bahasa Indonesia"), ("vi", "Tiếng Việt"), ("th", "ไทย"), ("tr", "Türkçe"), ("pl", "Polski")
    ]
    static let defaultsKey = "AgentPets.language"

    /// The saved choice, or "" to follow the system.
    static var chosen: String {
        let value = UserDefaults.standard.string(forKey: defaultsKey) ?? ""
        return names.contains { $0.code == value } ? value : ""
    }

    static func system() -> String {
        let preferred = Locale.preferredLanguages.first ?? "en"
        if preferred.hasPrefix("zh") {
            return ["Hant", "TW", "HK", "MO"].contains { preferred.contains($0) } ? "zh-Hant" : "zh-Hans"
        }
        let primary = String(preferred.prefix { $0 != "-" && $0 != "_" })
        if primary == "pt" { return "pt-BR" }
        return names.contains { $0.code == primary } ? primary : "en"
    }

    private(set) static var current = chosen.isEmpty ? system() : chosen
    fileprivate static var table = load(current)
    fileprivate static let english = load("en")

    static func choose(_ code: String) {
        UserDefaults.standard.set(code, forKey: defaultsKey)
        current = chosen.isEmpty ? system() : chosen
        table = load(current)
    }

    private static func load(_ code: String) -> [String: String] {
        guard let url = Bundle.main.url(forResource: code, withExtension: "json", subdirectory: "lang"),
              let data = try? Data(contentsOf: url),
              var strings = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        // The tables are shared with the Windows app; adapt the few platform words
        for key in ["src_prompt", "src_line_codex", "copy_next"] {
            strings[key] = strings[key]?
                .replacingOccurrences(of: "Windows PC", with: "Mac")
                .replacingOccurrences(of: "Windows", with: "Mac")
                .replacingOccurrences(of: "PC", with: "Mac")
                .replacingOccurrences(of: "ПК", with: "Mac")
                .replacingOccurrences(of: "Strg+V", with: "⌘V")
                .replacingOccurrences(of: "Ctrl+V", with: "⌘V")
                .replacingOccurrences(of: "Ctrl + V", with: "⌘V")
        }
        return strings
    }
}

func tr(_ key: String, _ values: [String: Any] = [:]) -> String {
    var text = Lang.table[key] ?? Lang.english[key] ?? key
    for (name, value) in values {
        text = text.replacingOccurrences(of: "{\(name)}", with: "\(value)")
    }
    return text
}

/// The reporter writes Chinese or English; other languages are matched from the English sentence.
func translated(_ sentence: String) -> String {
    if Lang.current == "en" || Lang.current == "zh-Hans" { return sentence }
    let range = NSRange(sentence.startIndex..., in: sentence)
    for (key, template) in Lang.english where key.hasPrefix("rep_") {
        var names: [String] = []
        var pattern = NSRegularExpression.escapedPattern(for: template)
        while let hole = pattern.range(of: #"\\\{\w+(\\\})?\}?"#, options: .regularExpression) {
            names.append(pattern[hole].filter { $0.isLetter || $0 == "_" })
            pattern.replaceSubrange(hole, with: "(.*?)")
        }
        guard let regex = try? NSRegularExpression(pattern: "^\(pattern)$"),
              let match = regex.firstMatch(in: sentence, range: range) else { continue }
        var values: [String: Any] = [:]
        for (index, name) in names.enumerated() {
            if let found = Range(match.range(at: index + 1), in: sentence) { values[name] = String(sentence[found]) }
        }
        return tr(key, values)
    }
    return sentence
}
