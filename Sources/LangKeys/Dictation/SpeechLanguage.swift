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
        guard writesTraditionalChinese else { return text }
        return text.applyingTransform(StringTransform("Hans-Hant"), reverse: false) ?? text
    }
}
