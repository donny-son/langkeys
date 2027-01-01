import CohereASR
import Foundation

/// A language the speech model can write, worked out from an input source's language tag.
struct SpeechLanguage: Hashable {
    let model: CohereAsrConfig.Language
    /// The model writes Chinese in simplified characters; the user's keyboard may not.
    let writesTraditionalChinese: Bool

    /// Nil for a language the model does not know, or a tag that is missing.
    init?(tag: String?) {
        guard let tag else { return nil }
        let language = Locale.Language(identifier: tag)
        guard let code = language.languageCode?.identifier,
            let model = CohereAsrConfig.Language(rawValue: code)
        else { return nil }
        self.model = model
        // Maximal, so zh-TW and zh-HK count as well as zh-Hant.
        let script = Locale.Language(identifier: language.maximalIdentifier).script?.identifier
        writesTraditionalChinese = code == "zh" && script == "Hant"
    }

    func finish(_ text: String) -> String {
        let text = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // With mixed languages there may be Japanese in it, whose characters are not simplified.
        let hasKana = text.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) }
        guard writesTraditionalChinese, !hasKana else { return text }
        return text.applyingTransform(StringTransform("Hans-Hant"), reverse: false) ?? text
    }
}

/// How a recording is to be written down.
struct SpeechOptions {
    var language: SpeechLanguage
    /// The languages that may come up besides `language`. Nil when there is only that one: the
    /// model is then told what it hears, instead of working it out.
    var mixedWith: [SpeechLanguage]?
    /// Keeps the "um"s and the repetitions.
    var isVerbatim = false
}

extension SpeechLanguage {
    /// Whether the text has letters that none of `languages` is written with. That is how it
    /// shows that the model took faint or noisy speech for some other language.
    static func hasOtherScript(_ text: String, than languages: [SpeechLanguage]) -> Bool {
        let codes = Set(languages.map(\.model.rawValue))
        let usesAccents = !codes.isSubset(of: ["en", "ko", "ja", "zh", "ar", "el"])
        return text.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x00C0...0x024F, 0x1E00...0x1EFF: return !usesAccents
            case 0x1100...0x11FF, 0x3130...0x318F, 0xAC00...0xD7AF: return !codes.contains("ko")
            case 0x0370...0x03FF, 0x1F00...0x1FFF: return !codes.contains("el")
            case 0x0400...0x04FF: return true
            case 0x0600...0x06FF, 0x0750...0x077F, 0x08A0...0x08FF: return !codes.contains("ar")
            case 0x3040...0x30FF, 0xFF66...0xFF9F: return !codes.contains("ja")
            case 0x3400...0x4DBF, 0x4E00...0x9FFF: return codes.isDisjoint(with: ["ja", "zh"])
            default: return false
            }
        }
    }

    /// Takes off the full stop a text ends with. An ellipsis, `?` and `!` stay.
    static func withoutFinalStop(_ text: String) -> String {
        guard let last = text.last, ".。".contains(last) else { return text }
        let rest = text.dropLast()
        if let before = rest.last, ".。".contains(before) { return text }
        return String(rest)
    }
}
