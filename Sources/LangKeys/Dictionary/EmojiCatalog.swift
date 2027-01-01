import Foundation

/// One emoji of a language, with the ways to say it. The first is the one shown.
struct EmojiLine {
    let symbol: String
    let spoken: [String]
    /// `EmojiCatalog.groups`.
    let group: Int
}

/// The voice emoji of one language, read once from `EmojiData` (scripts/emoji.py).
final class EmojiTable {
    let language: Language
    let lines: [EmojiLine]
    /// The lines as the dictionary lists them; `LexiconPreset.id` is what an edit is saved under.
    let presets: [LexiconPreset]
    private let exact: [String: Int]
    /// Korean ones again without their spaces.
    private let loose: [String: Int]
    private let bySymbol: [String: Int]
    private let byID: [String: Int]

    fileprivate init(_ language: Language) {
        self.language = language
        var lines = [EmojiLine]()
        var exact = [String: Int](), loose = [String: Int](), bySymbol = [String: Int]()
        var group = 0
        for row in EmojiData.table(language.code).split(separator: "\n") {
            if row.first == "#" {
                group = Int(row.dropFirst()) ?? 0
                continue
            }
            let fields = row.split(separator: "\t")
            guard fields.count == 2 else { continue }
            let line = EmojiLine(symbol: String(fields[0]), spoken: fields[1].split(separator: "|").map(String.init), group: group)
            for phrase in line.spoken {
                let words = Lexicon.normalize(phrase).split(whereSeparator: \.isWhitespace)
                let key = words.joined(separator: " ")
                if exact[key] == nil { exact[key] = lines.count }
                // "Herz Emoji" is also written "Herz-Emoji".
                if language == .german, key.hasSuffix(" emoji") {
                    let joined = key.dropLast(6) + "-emoji"
                    if exact[String(joined)] == nil { exact[String(joined)] = lines.count }
                }
                let joined = words.joined()
                if joined.unicodeScalars.contains(where: Lexicon.isHangul), loose[joined] == nil { loose[joined] = lines.count }
            }
            bySymbol[EmojiCatalog.plain(line.symbol)] = lines.count
            lines.append(line)
        }
        self.lines = lines
        self.exact = exact
        self.loose = loose
        self.bySymbol = bySymbol
        presets = lines.map { LexiconPreset(language, $0.spoken, $0.symbol, .emoji) }
        byID = Dictionary(presets.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// The line said as these normalized words.
    func index(of words: [String]) -> Int? {
        exact[words.joined(separator: " ")] ?? loose[words.joined()]
    }

    func line(for symbol: String) -> EmojiLine? {
        bySymbol[EmojiCatalog.plain(symbol)].map { lines[$0] }
    }

    func preset(for symbol: String) -> LexiconPreset? {
        bySymbol[EmojiCatalog.plain(symbol)].map { presets[$0] }
    }

    func preset(id: String) -> LexiconPreset? {
        byID[id].map { presets[$0] }
    }
}

enum EmojiCatalog {
    /// A stand-in for each group of Unicode's list, in the order of `EmojiLine.group`.
    static let groups = ["😀", "👋", "🐻", "🍔", "✈️", "⚽", "💡", "🔣", "🏁"]
    /// The most words a command takes up in a transcript.
    static let maxWords = 10

    /// The emoji Learnmoji teaches first, most wanted first.
    static let popular: [String] = EmojiData.popular.split(separator: " ").map(String.init)
    /// The sequences to read aloud, easy ones first.
    static let riddles: [[String]] = EmojiData.riddles.split(separator: "\n").map { $0.split(separator: " ").map(String.init) }

    private static var tables = [Language: EmojiTable]()
    private static let lock = NSLock()

    static func table(for language: Language) -> EmojiTable {
        lock.lock()
        defer { lock.unlock() }
        if let table = tables[language] { return table }
        let table = EmojiTable(language)
        tables[language] = table
        return table
    }

    /// A name as the command for it: "fire" is "fire emoji", "fuego" is "emoji de fuego".
    static func command(_ name: String, in language: Language) -> String {
        switch language {
        case .korean: return name + " 이모지"
        case .english, .dutch: return name + " emoji"
        case .german: return name + " Emoji"
        case .spanish, .portuguese: return "emoji de " + name
        case .french: return "émoji " + name
        case .italian, .greek, .polish, .vietnamese: return "emoji " + name
        case .arabic: return "إيموجي " + name
        case .japanese: return name + "の絵文字"
        case .chinese: return name + "表情"
        }
    }

    /// Without the variation selector: "❤️" and "❤" are one emoji.
    static func plain(_ symbol: String) -> String {
        String(String.UnicodeScalarView(symbol.unicodeScalars.filter { $0.value != 0xFE0F }))
    }
}

extension Lexicon {
    static func emojiPresets(for language: Language) -> [LexiconPreset] {
        EmojiCatalog.table(for: language).presets
    }
}
