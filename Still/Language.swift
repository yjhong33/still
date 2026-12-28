import Foundation

/// 앱 안에서 고른 언어. 고르지 않았으면 iPhone 설정을 따른다.
enum Language: String, CaseIterable {
    case system, ko, en
    static let key = "language"

    static var chosen: Language { Language(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .system }
    static var isKorean: Bool {
        switch chosen {
        case .ko: true
        case .en: false
        case .system: Locale.preferredLanguages.first?.hasPrefix("ko") ?? false
        }
    }
    static var locale: Locale { Locale(identifier: isKorean ? "ko_KR" : "en_US") }
}

/// 화면 문구. 한국어 문장이 그대로 열쇠이고, {0} {1} 자리에 값을 넣는다.
func tr(_ korean: String, _ values: Any...) -> String {
    var s = Language.isKorean ? korean : english[korean] ?? korean
    for (i, v) in values.enumerated() { s = s.replacingOccurrences(of: "{\(i)}", with: "\(v)") }
    return s
}
