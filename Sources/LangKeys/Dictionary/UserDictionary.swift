import Foundation

/// The dictionary as the user has set it up.
enum UserDictionary {
    /// Of the mapped keys, without repeats. Their built-in words and emoji names are understood.
    static func languages() -> [Language] {
        let sources = InputSourceManager.available()
        return languages(
            tags: ModifierKey.allCases.compactMap { key in
                let id = Preferences.shared.inputSourceID(for: key)
                return sources.first { $0.id == id }?.language
            })
    }

    static func languages(tags: [String]) -> [Language] {
        var languages: [Language] = []
        for code in tags.compactMap({ SpeechLanguage(tag: $0)?.model.rawValue }) {
            guard let language = Language.allCases.first(where: { $0.code == code }),
                !languages.contains(language)
            else { continue }
            languages.append(language)
        }
        return languages
    }

    static func lexicon() -> Lexicon {
        let prefs = Preferences.shared
        return Lexicon(
            languages: languages(), entries: prefs.dictionary, disabled: prefs.disabledWords,
            writesEmoji: prefs.writesEmoji)
    }

    /// Adds lines; one for a word that is there already takes its place.
    static func add(_ new: [LexiconEntry]) {
        Preferences.shared.dictionary = merged(Preferences.shared.dictionary, new)
    }

    static func merged(_ old: [LexiconEntry], _ new: [LexiconEntry]) -> [LexiconEntry] {
        new.reduce(old) { $0.saying($1.spoken, writes: $1.written) }
    }
}
