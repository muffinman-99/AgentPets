import Foundation

/// The app follows the system language: Chinese, otherwise English.
let isChinese = Locale.preferredLanguages.first?.hasPrefix("zh") ?? false

func L(_ zh: String, _ en: String) -> String { isChinese ? zh : en }
