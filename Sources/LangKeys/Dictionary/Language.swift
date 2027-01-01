import Foundation

/// The 14 dictation languages shared by the Cohere models.
enum Language: String, CaseIterable, Codable, Identifiable {
    case korean
    case english
    case spanish
    case french
    case german
    case italian
    case portuguese
    case dutch
    case arabic
    case greek
    case polish
    case vietnamese
    case japanese
    case chinese

    var id: String { rawValue }

    /// ISO 639-1, as the speech models name it.
    var code: String {
        switch self {
        case .korean: return "ko"
        case .english: return "en"
        case .spanish: return "es"
        case .french: return "fr"
        case .german: return "de"
        case .italian: return "it"
        case .portuguese: return "pt"
        case .dutch: return "nl"
        case .arabic: return "ar"
        case .greek: return "el"
        case .polish: return "pl"
        case .vietnamese: return "vi"
        case .japanese: return "ja"
        case .chinese: return "zh"
        }
    }

    var localeIdentifier: String {
        switch self {
        case .korean: return "ko-KR"
        case .english: return "en-US"
        case .spanish: return "es-ES"
        case .french: return "fr-FR"
        case .german: return "de-DE"
        case .italian: return "it-IT"
        case .portuguese: return "pt-BR"
        case .dutch: return "nl-NL"
        case .arabic: return "ar-SA"
        case .greek: return "el-GR"
        case .polish: return "pl-PL"
        case .vietnamese: return "vi-VN"
        case .japanese: return "ja-JP"
        case .chinese: return "zh-CN"
        }
    }

    /// In the language itself.
    var name: String {
        switch self {
        case .korean: return "한국어"
        case .english: return "English"
        case .spanish: return "Español"
        case .french: return "Français"
        case .german: return "Deutsch"
        case .italian: return "Italiano"
        case .portuguese: return "Português"
        case .dutch: return "Nederlands"
        case .arabic: return "العربية"
        case .greek: return "Ελληνικά"
        case .polish: return "Polski"
        case .vietnamese: return "Tiếng Việt"
        case .japanese: return "日本語"
        case .chinese: return "中文"
        }
    }

    /// For a key.
    var shortLabel: String {
        self == .korean ? "한" : code.uppercased()
    }

    var lettersLabel: String {
        switch self {
        case .korean: return "한글"
        case .japanese: return "かな"
        case .arabic: return "أبج"
        case .greek: return "ΑΒΓ"
        default: return "ABC"
        }
    }

    var hasCase: Bool { ![.korean, .arabic, .japanese].contains(self) }
    var typesLatin: Bool { hasCase && self != .greek }
    var usesAccents: Bool { typesLatin && self != .english }
    var usesHan: Bool { self == .japanese || self == .chinese }

    static func pair(stored: [String], preferred: [String] = Locale.preferredLanguages) -> [Language] {
        let saved = stored.compactMap(Language.init(rawValue:))
        if saved.count == 2, saved[0] != saved[1] { return saved }
        return preferredPair(preferred)
    }

    static func preferredPair(_ tags: [String] = Locale.preferredLanguages) -> [Language] {
        var pair = [Language]()
        for tag in tags + ["en", "ko"] {
            let code = tag.lowercased().prefix { $0 != "-" && $0 != "_" }
            if let language = allCases.first(where: { $0.code == code }), !pair.contains(language) {
                pair.append(language)
                if pair.count == 2 { break }
            }
        }
        return pair
    }
}

extension Array where Element == Language {
    // Compact requires a hint. English performed better on the Korean/English fixtures.
    var compactHint: Language {
        Set(self) == [.korean, .english] ? .english : first ?? .english
    }

    func hasOtherScript(_ text: String) -> Bool {
        let accents = contains(where: \.usesAccents)
        return text.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x00C0...0x024F, 0x1E00...0x1EFF: return !accents
            case 0x1100...0x11FF, 0x3130...0x318F, 0xAC00...0xD7AF: return !contains(.korean)
            case 0x0370...0x03FF, 0x1F00...0x1FFF: return !contains(.greek)
            case 0x0400...0x04FF: return true
            case 0x0600...0x06FF, 0x0750...0x077F, 0x08A0...0x08FF: return !contains(.arabic)
            case 0x3040...0x30FF, 0xFF66...0xFF9F: return !contains(.japanese)
            case 0x3400...0x4DBF, 0x4E00...0x9FFF: return !contains(where: \.usesHan)
            default: return false
            }
        }
    }

    /// What the key that switches between the two shows.
    var switchLabel: String {
        if Set(self) == [.korean, .english] { return "한/영" }
        return map(\.shortLabel).joined(separator: "/")
    }
}

extension Character {
    var isCJK: Bool {
        guard let value = unicodeScalars.first?.value else { return false }
        return (0x3000...0x30FF).contains(value) || (0x3400...0x9FFF).contains(value)
            || (0xFF01...0xFF9F).contains(value)
    }
}
